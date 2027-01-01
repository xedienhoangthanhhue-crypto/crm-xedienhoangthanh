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

type Findable = { seq: number; last3: string; mask: string }

/** Khách đã chọn dòng nào trên trang /luot: `key` cố định của dòng đó, `byNumber` = gõ bằng số thứ tự. */
export type Picked = { text: string; key: string; byNumber: boolean }

/** Gõ xong mà chỉ ra đúng một người thì ghim người đó, số có dồn lên vẫn theo đúng người. */
export function pick<T extends Findable & { key: string }>(rows: readonly T[], text: string): Picked {
  const found = findMatches(rows, text)
  const one = found.length === 1 ? found[0] : undefined
  return { text, key: one?.key ?? '', byNumber: one !== undefined && String(one.seq) === text.trim() }
}

/** Những dòng hiện cho khách. Số thứ tự đổi liên tục nên số gõ cũ không ghim được ai thì không đoán. */
export function resolvePicked<T extends Findable & { key: string }>(rows: readonly T[], p: Picked): T[] {
  if (p.key) return rows.filter((w) => w.key === p.key)
  return p.text.replace(/\D/g, '').length >= 3 ? findMatches(rows, p.text) : []
}

/**
 * Khách gõ kiểu nào cũng ra: số thứ tự, 3 số cuối, số che "0352***727", hoặc đủ 10 số.
 * Trang công khai chỉ có SĐT che (4 số đầu + 3 số cuối) nên so khớp ngay trên máy khách, không cần số đầy đủ ở máy chủ.
 */
export function findMatches<T extends Findable>(rows: readonly T[], input: string): T[] {
  let d = input.replace(/\D/g, '')
  if (!d) return []
  const bySeq = rows.filter((w) => String(w.seq) === d)
  if (bySeq.length > 0) return bySeq
  if (d.startsWith('84') && d.length >= 11) d = `0${d.slice(2)}`
  // Chỉ khớp khi gõ đúng 3 số cuối, hoặc từ 7 số trở lên (số che / đủ số). 4-6 số lẻ không đoán đuôi.
  if (d.length !== 3 && d.length < 7) return []
  const last3 = d.slice(-3)
  const first4 = d.length >= 7 ? d.slice(0, 4) : ''
  return rows.filter((w) => w.last3 === last3 && (!first4 || !w.mask || w.mask.slice(0, 4) === first4))
}
