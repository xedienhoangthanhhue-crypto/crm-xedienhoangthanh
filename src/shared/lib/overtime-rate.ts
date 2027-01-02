/** Một mức trong bảng giá bù giờ của máy chủ (`overtime_rates`): trễ từ `fromMin` phút thì thu `amount` mỗi xe. */
export type OvertimeRate = { fromMin: number; amount: number }

/** Mức bù giờ ứng với số phút trễ (chỉ để xem; số tiền thu luôn lấy từ máy chủ). Dưới mức đầu → null. */
export function overtimeLevel(rates: readonly { fromMin: number }[], minutes: number): number | null {
  let level: number | null = null
  for (const r of rates) if (r.fromMin <= minutes && r.fromMin > (level ?? -1)) level = r.fromMin
  return level
}

/** Gói 30 phút được trễ tới 6 phút không thu (chủ chốt 02/01/2027); gói khác theo mức đầu của bảng giá. */
export const SHORT_TOUR_MIN = 30
export const SHORT_TOUR_FREE_MIN = 6

/** Tên mức theo khoảng phút, vd "Trễ 10–14 phút"; mức cuối "Trễ từ 30 phút". */
export function rangeLabel(rates: readonly OvertimeRate[], i: number): string {
  const from = rates[i]?.fromMin
  const next = rates[i + 1]?.fromMin
  return next ? `Trễ ${from}–${next - 1} phút` : `Trễ từ ${from} phút`
}

/**
 * Tiền bù giờ TẠM TÍNH để lái xe báo khách, tra đúng bảng giá máy chủ. Không gửi lên server:
 * số thu thật do máy chủ chốt lúc trả khách (`private.ot_max`). Chưa tải được bảng giá → null.
 */
export function overtimeFee(
  late: number,
  rates: readonly OvertimeRate[],
  cars: number,
  durationMin: number | null = null,
): number | null {
  if (rates.length === 0) return null
  if (durationMin === SHORT_TOUR_MIN && late <= SHORT_TOUR_FREE_MIN) return 0
  const level = overtimeLevel(rates, late)
  const hit = rates.find((r) => r.fromMin === level)
  return hit ? hit.amount * Math.max(1, cars) : 0
}
