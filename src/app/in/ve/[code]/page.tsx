import { notFound, redirect } from 'next/navigation'
import { getReceiptOrder, PrintReceipt } from '@/features/sales'
import { getAccess } from '@/features/shell'

/** Trang in vé 80mm (M03): dữ liệu đọc từ máy chủ, kiểm quyền xem đơn. `?mode=bugio` = phiếu thu bù giờ. */
export default async function InVePage({
  params,
  searchParams,
}: {
  params: Promise<{ code: string }>
  searchParams: Promise<{ mode?: string; print?: string }>
}) {
  const access = await getAccess()
  if (!access) redirect('/')
  if (!access.permissions.includes('ticket.view')) notFound()
  const { code } = await params
  const { mode, print } = await searchParams
  const found = await getReceiptOrder(decodeURIComponent(code))
  if (!found) notFound()
  return (
    <PrintReceipt
      order={found.order}
      mode={mode === 'bugio' ? 'bugio' : 've'}
      bank={found.bank}
      autoPrint={print === '1'}
    />
  )
}
