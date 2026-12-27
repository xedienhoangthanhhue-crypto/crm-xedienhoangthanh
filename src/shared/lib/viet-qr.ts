/** Tài khoản công ty nhận chuyển khoản (cài đặt `bank_code`, `bank_acc`, `bank_name`). */
export type Bank = { bankCode: string; bankAcc: string; bankName: string }

/** QR VietQR (M03). Trả '' nếu chưa cài tài khoản. */
export function vietQrUrl(bank: Bank | null, amount: number, ref: string): string {
  if (!bank?.bankCode || !bank.bankAcc) return ''
  const q = new URLSearchParams({ amount: String(amount), addInfo: ref, accountName: bank.bankName })
  return `https://img.vietqr.io/image/${encodeURIComponent(bank.bankCode)}-${encodeURIComponent(bank.bankAcc)}-compact2.png?${q}`
}

/** Nội dung chuyển khoản bù giờ: quầy và máy lái xe phải ghi giống nhau để kế toán dò được. */
export const overtimeRef = (orderCode: string) => `${orderCode} tien bu gio`
