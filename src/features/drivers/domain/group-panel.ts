export type GroupCandidate = { code: string; name: string; car: string }
export type GroupPick = {
  orderCode: string
  remaining: number
  pending: number
  free: number
  candidates: GroupCandidate[]
}
export type GroupIncoming = { id: number; fromName: string; routeName: string; expiresAt: string }
export type GroupOutgoing = {
  id: number
  toName: string
  status: 'pending' | 'accepted' | 'declined' | 'expired'
}
export type GroupPanel = { pick: GroupPick | null; incoming: GroupIncoming[]; outgoing: GroupOutgoing[] }

export const EMPTY_GROUP_PANEL: GroupPanel = { pick: null, incoming: [], outgoing: [] }

/** Chọn tối đa `free` lái xe: bấm lại để bỏ chọn, đủ rồi thì không chọn thêm. */
export function toggleCandidate(selected: string[], code: string, free: number): string[] {
  if (selected.includes(code)) return selected.filter((c) => c !== code)
  if (selected.length >= free) return selected
  return [...selected, code]
}

export const OUTGOING_LABEL: Record<GroupOutgoing['status'], string> = {
  pending: 'Chờ trả lời…',
  accepted: 'Đã đồng ý',
  declined: 'Từ chối',
  expired: 'Hết hạn',
}
