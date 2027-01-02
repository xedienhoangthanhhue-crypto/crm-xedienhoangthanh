/** Một mức trong bảng giá bù giờ của máy chủ (`overtime_rates`): trễ từ `fromMin` phút thì thu `amount` mỗi xe. */
export type OvertimeRate = { fromMin: number; amount: number }

/** Mức bù giờ ứng với số phút trễ (chỉ để xem; số tiền thu luôn lấy từ máy chủ). Dưới mức đầu → null. */
export function overtimeLevel(rates: readonly { fromMin: number }[], minutes: number): number | null {
  let level: number | null = null
  for (const r of rates) if (r.fromMin <= minutes && r.fromMin > (level ?? -1)) level = r.fromMin
  return level
}

/** Mức của khoản ĐÃ chốt tiền: chốt theo bảng giá cũ mà nay dưới mức đầu thì xếp vào mức đầu, để quầy vẫn thấy mà thu. */
export function chargedLevel(rates: readonly { fromMin: number }[], minutes: number): number | null {
  const level = overtimeLevel(rates, minutes)
  if (level !== null || rates.length === 0) return level
  return Math.min(...rates.map((r) => r.fromMin))
}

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
export function overtimeFee(late: number, rates: readonly OvertimeRate[], cars: number): number | null {
  if (rates.length === 0) return null
  const level = overtimeLevel(rates, late)
  const hit = rates.find((r) => r.fromMin === level)
  return hit ? hit.amount * Math.max(1, cars) : 0
}
