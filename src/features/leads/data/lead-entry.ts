import 'server-only'
import { createClient } from '@/lib/supabase/server'
import { canSellDirect, type LeadMatch } from '../domain/lead'
import { boardPayload, leadIdSchema } from '../schemas'

/**
 * Một khách CTV hôm nay để Bán nhanh điền sẵn (nút "Bán vé" ở bảng Khách CTV).
 * Chỉ trả SĐT che; lúc bán gửi mã giữ chỗ, máy chủ tự lấy SĐT + CTV. Đã bán / đã vào hàng chờ / không có → null.
 */
export async function getLeadEntry(id: string | undefined): Promise<LeadMatch | null> {
  if (!id || !leadIdSchema.safeParse(id).success) return null
  const supabase = await createClient()
  const { data } = await supabase.rpc('lead_board', { p_q: '' })
  const p = boardPayload.safeParse(data)
  const r = p.success ? p.data.rows.find((x) => x.id === id) : undefined
  if (!r || !canSellDirect({ status: r.status, inWaitlist: r.in_waitlist })) return null
  return {
    id: r.id,
    createdAt: r.created_at,
    customerName: r.customer_name ?? '',
    phoneMasked: r.phone_masked,
    guests: r.guests,
    routeCode: r.route_code ?? '',
    routeName: r.route_name ?? '',
    ctvCode: r.ctv_code,
    ctvName: r.ctv_name ?? '',
  }
}
