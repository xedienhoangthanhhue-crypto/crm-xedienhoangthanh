const MINUTE = 60_000

/**
 * Đồng hồ chuyến, dùng chung cho mọi màn hình (chủ yêu cầu 26/12/2026: gói 60 phút thì chạy đúng 60 phút).
 * - Trong gói: hết TRỌN một phút mới trừ. Vừa quét vé: còn 60; đủ 1 phút: còn 59.
 * - Quá gói: làm tròn LÊN đúng như máy chủ tính bù giờ (quá 5 phút 1 giây = 6 phút), để số phút khớp số tiền.
 * `left` âm = quá giờ; gói không tính giờ → `left` null. Chỉ để xem; tiền luôn do máy chủ tính.
 */
export function tripClock(
  startedAt: string | null,
  durationMin: number | null,
  nowMs: number,
): { ran: number; left: number | null } {
  const start = startedAt ? Date.parse(startedAt) : Number.NaN
  if (Number.isNaN(start)) return { ran: 0, left: null }
  const elapsed = Math.max(0, nowMs - start)
  if (durationMin === null || durationMin <= 0) return { ran: Math.floor(elapsed / MINUTE), left: null }
  const rest = durationMin * MINUTE - elapsed
  const left = rest >= 0 ? Math.ceil(rest / MINUTE) : -Math.ceil(-rest / MINUTE)
  return { ran: durationMin - left, left }
}
