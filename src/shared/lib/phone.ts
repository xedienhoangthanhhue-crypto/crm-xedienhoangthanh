/** SĐT chuẩn hoá một hàm duy nhất (AGENTS 29): bỏ ký tự không phải số, 84… → 0… */
export function normalizePhone(value: string | null | undefined): string {
  let digits = String(value ?? '').replace(/\D/g, '')
  if (digits.startsWith('84') && digits.length >= 11) digits = `0${digits.slice(2)}`
  return digits
}
