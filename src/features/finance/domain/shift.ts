/** Chốt ca: chỉ phần hiển thị. Thuần (AGENTS 3). Số "theo máy" do máy chủ tính (shift_preview). */

export type CounterExpected = {
  counter: string
  orders: number
  cashSales: number
  cashOrders: number
  cashRefund: number
  cash: number
  transferSales: number
  transferOrders: number
  transferRefund: number
  transfer: number
  /** Tiền bù giờ quầy này đã thu trong ngày (đã nằm trong `cash` / `transfer`). */
  overtimeCash: number
  overtimeTransfer: number
}

export type ShiftPreview = { counters: CounterExpected[]; roadCash: number }

/** Ô nhập tiền: chỉ giữ chữ số, chấm hàng nghìn cho dễ đọc ("1800000" → "1.800.000"). */
export function moneyInput(raw: string): string {
  const digits = raw
    .replace(/\D/g, '')
    .replace(/^0+(?=\d)/, '')
    .slice(0, 10)
  return digits.replace(/\B(?=(\d{3})+(?!\d))/g, '.')
}

export type Gap = { kind: 'match' | 'short' | 'over'; amount: number }

/** So số đếm được với số theo máy. */
export function gap(counted: number, expected: number): Gap {
  const d = counted - expected
  return { kind: d === 0 ? 'match' : d < 0 ? 'short' : 'over', amount: Math.abs(d) }
}
