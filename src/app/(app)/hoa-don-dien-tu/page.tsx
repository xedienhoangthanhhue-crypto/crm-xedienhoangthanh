import { EinvoiceScreen } from '@/features/einvoice'
import { getEinvoiceList } from '@/features/einvoice/server'
import { requireView } from '@/features/shell'

// Server Action xuất hóa đơn chạy trong function của trang này; Viettel khuyến nghị timeout 60–90s
export const maxDuration = 120

export default async function HoaDonDienTuPage() {
  const access = await requireView('einvoice')
  const res = await getEinvoiceList()
  if (!res) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được danh sách hóa đơn. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <EinvoiceScreen
      data={res.data}
      configured={res.configured}
      canIssue={access.permissions.includes('finance.einvoice_issue')}
    />
  )
}
