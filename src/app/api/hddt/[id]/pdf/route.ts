import { NextResponse } from 'next/server'
import { getInvoicePdf } from '@/features/einvoice/server'
import { createClient } from '@/lib/supabase/server'

const NO_STORE = { 'Cache-Control': 'no-store' }

/** Tải PDF hóa đơn trực tiếp từ Viettel (không lưu file). Chỉ người có finance.einvoice_view. */
export async function GET(_req: Request, ctx: { params: Promise<{ id: string }> }) {
  const { id } = await ctx.params
  const n = Number(id)
  if (!Number.isInteger(n) || n <= 0)
    return NextResponse.json({ error: 'Hóa đơn không hợp lệ' }, { status: 400, headers: NO_STORE })
  const supabase = await createClient()
  const { data: claims } = await supabase.auth.getClaims()
  if (!claims?.claims)
    return NextResponse.json({ error: 'Cần đăng nhập CRM' }, { status: 401, headers: NO_STORE })
  const { data } = await supabase.rpc('my_access')
  const perms = (data as { permissions?: unknown } | null)?.permissions
  if (!Array.isArray(perms) || !perms.includes('finance.einvoice_view'))
    return NextResponse.json({ error: 'Bạn không có quyền xem hóa đơn' }, { status: 403, headers: NO_STORE })
  const r = await getInvoicePdf(n)
  if (!r.ok) return NextResponse.json({ error: r.error }, { status: r.status, headers: NO_STORE })
  return new NextResponse(r.bytes as BodyInit, {
    headers: {
      'Content-Type': 'application/pdf',
      'Content-Disposition': `attachment; filename="HDDT-${r.name}.pdf"`,
      ...NO_STORE,
    },
  })
}
