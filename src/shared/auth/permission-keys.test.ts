import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import { describe, expect, it } from 'vitest'
import { PERMISSION_KEYS } from './permission-keys'

const dir = join(process.cwd(), 'supabase', 'migrations')

/** Gom khoá quyền từ mọi block `-- permissions:begin … -- permissions:end` trong migration. */
function keysFromMigrations(): string[] {
  const keys: string[] = []
  for (const f of readdirSync(dir).filter((n) => n.endsWith('.sql'))) {
    const sql = readFileSync(join(dir, f), 'utf8')
    for (const m of sql.matchAll(/-- permissions:begin([\s\S]*?)-- permissions:end/g)) {
      for (const k of (m[1] ?? '').matchAll(/\('([a-z_]+\.[a-z_]+)'/g)) if (k[1]) keys.push(k[1])
    }
  }
  return keys
}

describe('permission-keys', () => {
  it('khớp bảng permissions trong migration', () => {
    expect([...PERMISSION_KEYS].sort()).toEqual(keysFromMigrations().sort())
  })
  it('không trùng khoá', () => {
    expect(new Set(PERMISSION_KEYS).size).toBe(PERMISSION_KEYS.length)
  })
})
