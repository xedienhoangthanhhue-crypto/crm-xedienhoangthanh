import { notFound, redirect } from 'next/navigation'
import { getReceiptOrder, PrintReceipt } from '@/features/sales'
import { getAccess } from '@/features/shell'

/** Trang in vé 80mm (M03): dữ liệu đọc từ máy chủ, kiểm quyền xem đơn. `?mode=bugio` = phiếu thu bù giờ. */
export default async function InVePage({
  params,
  searchParams,
}: {
  params: Promise<{ code: string }>
  searchParams: Promise<{ mode?: string; print?: string; codes?: string; noqr?: string }>
}) {
  const access = await getAccess()
  if (!access) redirect('/')
  if (!access.permissions.includes('ticket.view')) notFound()
  const { code } = await params
  const { mode, print, codes, noqr } = await searchParams
  // In lại để BÁN LẠI cho khách mới (chủ chốt 22/12/2026): bỏ mã QR (QR dẫn tới chuyến cũ, lái xe không nhận chuyến từ vé này)
  const strip = <T extends { track?: unknown }>(o: T): T => (noqr === '1' ? { ...o, track: undefined } : o)
  const first = decodeURIComponent(code)
  const found = await getReceiptOrder(first)
  if (!found) notFound()
  // đoàn nhiều xe: mỗi xe một vé, in nối tiếp (tối đa 15 vé)
  const rest = (codes ?? '')
    .split(',')
    .map((c) => c.trim())
    .filter((c) => c && c !== first)
    .slice(0, 15)
  const more = (await Promise.all(rest.map((c) => getReceiptOrder(c))))
    .filter((x): x is NonNullable<typeof x> => x !== null)
    .map((x) => strip(x.order))
  return (
    <PrintReceipt
      order={strip(found.order)}
      mode={mode === 'bugio' ? 'bugio' : 've'}
      bank={found.bank}
      autoPrint={print === '1'}
      more={more}
    />
  )
}
