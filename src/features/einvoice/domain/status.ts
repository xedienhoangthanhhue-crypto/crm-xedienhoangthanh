export type InvoiceStatus = 'dang_gui' | 'da_phat_hanh' | 'chua_co_so' | 'khong_ro' | 'loi_du_lieu'

export const STATUS_LABEL: Record<InvoiceStatus, string> = {
  dang_gui: 'Đang gửi',
  da_phat_hanh: 'Đã phát hành',
  chua_co_so: 'Chờ Viettel cấp số',
  khong_ro: 'Không rõ kết quả',
  loi_du_lieu: 'Viettel từ chối',
}

/** Trạng thái cần bấm "Kiểm tra lại" (không bao giờ bấm Xuất lại). */
export const NEEDS_RECHECK: InvoiceStatus[] = ['dang_gui', 'chua_co_so', 'khong_ro']

/** Mã lỗi Viettel → câu dễ hiểu cho kế toán. */
export function viettelMessage(code: string): string {
  const c = code.toUpperCase()
  if (c.includes('INVOICE_SERIAL_NOT_FOUND') || c.includes('NULLPOINTER'))
    return 'Mẫu số / ký hiệu chưa đúng hoặc thông báo phát hành chưa hoạt động. Kiểm tra ở Cài đặt hóa đơn và trên web SInvoice'
  if (c.includes('TAX_CODE_INVALID')) return 'Mã số thuế không hợp lệ'
  if (c.includes('VAT_AMOUNT_INVALID') || c.includes('VAT_PERCENTAGE_INVALID'))
    return 'Thuế suất / tiền thuế không hợp lệ. Kiểm tra thuế suất trong Cài đặt hóa đơn'
  if (c.includes('IVI_TOTAL_A_WITHOUT_TAX')) return 'Lỗi tính tiền dòng hàng. Báo kỹ thuật'
  if (c.includes('JSON_PARSE_ERROR')) return 'Lỗi dữ liệu gửi đi. Báo kỹ thuật'
  if (c.includes('BUYER_EMAIL_ADDRESS_FORMAT')) return 'Email nhận hóa đơn sai định dạng'
  if (c === 'SINVOICE_LOGIN' || c.includes('LOGIN'))
    return 'Không đăng nhập được Viettel. Kiểm tra tài khoản trong cấu hình máy chủ'
  return `Viettel từ chối: ${code}`
}
