import { NextResponse } from 'next/server'
import { downloadPhoto } from '@/features/ticketing/server'
import { createClient } from '@/lib/supabase/server'

const NO_STORE = { 'Cache-Control': 'no-store' }

/**
 * Ảnh trả khách theo link cố định. Ảnh không bao giờ đổi nên trình duyệt của người xem giữ 1 ngày, khỏi tải lại
 * mỗi lần trang tự làm mới (26/12/2026: link ký đổi mỗi 15 giây làm tốn 2,5 GB). Quyền: ticket.view + RLS của kho.
 */
export async function GET(_req: Request, ctx: { params: Promise<{ path: string[] }> }) {
  const { path } = await ctx.params
  const supabase = await createClient()
  const { data: claims } = await supabase.auth.getClaims()
  if (!claims?.claims)
    return NextResponse.json({ error: 'Cần đăng nhập CRM' }, { status: 401, headers: NO_STORE })
  const { data } = await supabase.rpc('my_access')
  const perms = (data as { permissions?: unknown } | null)?.permissions
  if (!Array.isArray(perms) || !perms.includes('ticket.view'))
    return NextResponse.json({ error: 'Bạn không có quyền xem ảnh' }, { status: 403, headers: NO_STORE })
  const name = path.join('/')
  const photo = await downloadPhoto(name)
  if (!photo) return NextResponse.json({ error: 'Không tìm thấy ảnh' }, { status: 404, headers: NO_STORE })
  return new NextResponse(photo, {
    headers: {
      'Content-Type': name.endsWith('.png') ? 'image/png' : 'image/jpeg',
      'Cache-Control': 'private, max-age=86400, immutable',
    },
  })
}
