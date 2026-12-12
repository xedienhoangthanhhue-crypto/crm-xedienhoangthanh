export type TurnRow = { seq: number; guests: number; called: boolean }

/** Xe trống thật sự: xe sẵn sàng trừ vé đã mua đang chờ xe. */
export function freeCarsFor(ready: number, boughtWaiting: number): number {
  return Math.max(0, ready - boughtWaiting)
}

/**
 * Người nào sắp tới lượt: theo thứ tự đăng ký, cộng dồn số xe cần cho tới khi hết xe trống.
 * Người đã được gọi đang giữ xe riêng nên không tính vào số xe trống còn lại.
 */
export function nextUp(rows: readonly TurnRow[], free: number): Set<number> {
  const out = new Set<number>()
  let left = free
  for (const r of rows) {
    if (r.called) continue
    const need = Math.max(1, Math.ceil(r.guests / 7))
    if (need > left) break
    out.add(r.seq)
    left -= need
  }
  return out
}
