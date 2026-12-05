import { NextResponse } from 'next/server'
import { getGps } from '@/features/fleet/server'
import { createClient } from '@/lib/supabase/server'

/** Vị trí xe từ GoTrack (thay legacy/api/gps.js). Chỉ người có quyền fleet.gps; không bao giờ lộ mã GPS ra trình duyệt. */
export async function GET() {
  const supabase = await createClient()
  const { data: claims } = await supabase.auth.getClaims()
  if (!claims?.claims)
    return NextResponse.json(
      { error: 'Cần đăng nhập CRM' },
      { status: 401, headers: { 'Cache-Control': 'no-store' } },
    )
  const { data } = await supabase.rpc('my_access')
  const perms = (data as { permissions?: unknown } | null)?.permissions
  if (!Array.isArray(perms) || !perms.includes('fleet.gps')) {
    return NextResponse.json(
      { error: 'Bạn không có quyền xem bản đồ xe' },
      { status: 403, headers: { 'Cache-Control': 'no-store' } },
    )
  }
  const r = await getGps()
  return NextResponse.json(r.body, { status: r.status, headers: { 'Cache-Control': 'no-store' } })
}
