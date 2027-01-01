// Chạy supabase/migrations + seed + supabase/tests/database/*.test.sql trên Postgres nhúng (PGlite)
// với stub của Supabase và một shim pgTAP tối giản. Dùng khi máy không có Docker.
// KHÔNG thay thế `supabase db reset` + `supabase test db` (pgTAP thật) trên CI.
import { readdirSync, readFileSync } from 'node:fs'
import { PGlite } from '@electric-sql/pglite'

const root = new URL('../supabase/', import.meta.url)
const list = (sub, suffix) =>
  readdirSync(new URL(sub, root))
    .filter((f) => f.endsWith(suffix))
    .sort()
const read = (sub, f) => readFileSync(new URL(`${sub}${f}`, root), 'utf8')

const stub = `
create role anon nologin; create role authenticated nologin; create role service_role nologin;
create schema auth; create schema storage; create schema extensions;
create table auth.users (id uuid primary key default gen_random_uuid(), email text, raw_user_meta_data jsonb default '{}'::jsonb);
create function auth.uid() returns uuid language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claim.sub', true), ''),
                  (nullif(current_setting('request.jwt.claims', true), '')::jsonb) ->> 'sub')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
create table storage.buckets (id text primary key, name text, public boolean default false, file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid, metadata jsonb);
alter table storage.objects enable row level security;
create function storage.foldername(name text) returns text[] language sql as $$ select string_to_array(name, '/') $$;
create publication supabase_realtime;
grant usage on schema auth, extensions to anon, authenticated;
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
`

// Shim pgTAP: chỉ các hàm test dùng; không đếm kế hoạch.
const pgtapShim = `
create function no_plan() returns text language sql as $$ select '# no plan' $$;
create function plan(int) returns text language sql as $$ select '# plan' $$;
create function finish() returns setof text language sql as $$ select '# finish' $$;
create function ok(boolean, text default '') returns text language sql as $$
  select case when coalesce($1, false) then 'ok - ' || $2 else 'not ok - ' || $2 end $$;
create function is(anyelement, anyelement, text default '') returns text language sql as $$
  select case when $1 is not distinct from $2 then 'ok - ' || $3
         else 'not ok - ' || $3 || ' (có: ' || coalesce($1::text, 'NULL') || ', cần: ' || coalesce($2::text, 'NULL') || ')' end $$;
create function isnt(anyelement, anyelement, text default '') returns text language sql as $$
  select case when $1 is distinct from $2 then 'ok - ' || $3 else 'not ok - ' || $3 end $$;
create function throws_ok(sql text, errcode text, errmsg text default null, descr text default '') returns text
language plpgsql as $$
begin
  execute sql;
  return 'not ok - ' || descr || ' (không báo lỗi)';
exception when others then
  if sqlstate = errcode and (errmsg is null or sqlerrm like errmsg) then return 'ok - ' || descr; end if;
  return 'not ok - ' || descr || ' (lỗi ' || sqlstate || ': ' || sqlerrm || ')';
end $$;
create function lives_ok(sql text, descr text default '') returns text language plpgsql as $$
begin
  execute sql;
  return 'ok - ' || descr;
exception when others then
  return 'not ok - ' || descr || ' (' || sqlerrm || ')';
end $$;
`

const db = new PGlite()
await db.exec(stub)
let failed = false

for (const f of list('migrations/', '.sql')) {
  try {
    await db.exec(read('migrations/', f))
    console.log(`OK    migrations/${f}`)
  } catch (e) {
    console.log(`LỖI   migrations/${f}: ${e.message}`)
    process.exit(1)
  }
}
try {
  await db.exec(read('', 'seed.sql'))
  console.log('OK    seed.sql')
} catch (e) {
  console.log(`LỖI   seed.sql: ${e.message}`)
  process.exit(1)
}

await db.exec(pgtapShim)
let totalOk = 0
let totalBad = 0
for (const f of list('tests/database/', '.test.sql')) {
  try {
    const results = await db.exec(read('tests/database/', f))
    const lines = results.flatMap((r) => r.rows.map((row) => Object.values(row)[0])).filter((v) => typeof v === 'string')
    const bad = lines.filter((l) => l.startsWith('not ok'))
    const good = lines.filter((l) => l.startsWith('ok'))
    totalOk += good.length
    totalBad += bad.length
    console.log(`${bad.length ? 'LỖI ' : 'OK   '} tests/${f}: ${good.length} đạt, ${bad.length} lỗi`)
    for (const b of bad) console.log(`        ${b}`)
    if (bad.length) failed = true
  } catch (e) {
    failed = true
    console.log(`LỖI   tests/${f}: ${e.message}`)
    // file lỗi giữa chừng không kéo các file sau lỗi theo
    await db.exec('rollback; reset role;').catch(() => undefined)
  }
}
console.log(`Tổng: ${totalOk} đạt, ${totalBad} lỗi`)
process.exit(failed ? 1 : 0)
