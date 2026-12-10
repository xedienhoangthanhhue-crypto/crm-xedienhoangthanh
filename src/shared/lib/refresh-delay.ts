/** Hai lần tải lại cùng một máy cách nhau tối thiểu (tránh dồn khi bán / trả khách liên tục). */
export const MIN_GAP_MS = 5000

/** Chờ bao lâu trước lần tải kế tiếp: ngẫu nhiên trong [min, max] nhưng không sớm hơn `last + MIN_GAP_MS`. */
export function nextRefreshDelay(
  now: number,
  last: number,
  min: number,
  max: number,
  rand = Math.random(),
): number {
  const jitter = min + rand * (max - min)
  return Math.max(jitter, last + MIN_GAP_MS - now)
}
