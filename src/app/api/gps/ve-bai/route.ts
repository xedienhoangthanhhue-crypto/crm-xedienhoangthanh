import { NextResponse } from 'next/server'
import { carWhere, getArrived, getGps } from '@/features/fleet/server'
import { createClient } from '@/lib/supabase/server'

/** Lái xe, quầy, điều hành, giám đốc (chủ chốt 26/12/2026). */
const ALLOWED = ['fleet.gps', 'queue.self', 'queue.reorder', 'queue.view']
const noStore = { 'Cache-Control': 'no-store' }

/** Xe đã về bãi chưa, còn cách bao xa. Lái xe xem được nên KHÔNG trả toạ độ (toạ độ chỉ ở /api/gps, quyền fleet.gps). */
export async function GET() {
  const supabase = await createClient()
  const { data: claims } = await supabase.auth.getClaims()
  if (!claims?.claims)
    return NextResponse.json({ error: 'Cần đăng nhập CRM' }, { status: 401, headers: noStore })
  const { data } = await supabase.rpc('my_access')
  const perms = (data as { permissions?: unknown } | null)?.permissions
  if (!Array.isArray(perms) || !ALLOWED.some((p) => perms.includes(p)))
    return NextResponse.json({ error: 'Bạn không có quyền xem vị trí xe' }, { status: 403, headers: noStore })
  const r = await getGps()
  if ('error' in r.body) return NextResponse.json(r.body, { status: r.status, headers: noStore })
  const now = Date.now()
  const cars = r.body.cars.map((c) => carWhere(c, now))
  // GPS đang lỗi (dữ liệu cũ) thì không tự ghi xe về bãi
  const arrived = r.body.stale ? [] : await getArrived(cars)
  return NextResponse.json(
    { at: r.body.at, stale: r.body.stale, cars, arrived },
    { status: r.status, headers: noStore },
  )
}
