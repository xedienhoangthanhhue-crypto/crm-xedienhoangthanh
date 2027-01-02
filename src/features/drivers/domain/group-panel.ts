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
/** Đoàn của vé đang chạy: tổng số xe, còn thiếu mấy, các xe đã nhận vé. */
export type GroupTeam = { size: number; remaining: number; cars: string[] }
export type GroupPanel = {
  pick: GroupPick | null
  incoming: GroupIncoming[]
  outgoing: GroupOutgoing[]
  team: GroupTeam | null
}

export const EMPTY_GROUP_PANEL: GroupPanel = { pick: null, incoming: [], outgoing: [], team: null }

/** Câu báo đoàn đủ hay thiếu xe. Vé lẻ (1 xe) thì không báo. */
export function teamStatus(team: GroupTeam | null): { full: boolean; text: string } | null {
  if (!team || team.size < 2) return null
  const cars = team.cars.map((c) => `xe ${c}`).join(', ')
  if (team.remaining > 0) {
    return {
      full: false,
      text: `Đoàn ${team.size} xe, còn thiếu ${team.remaining} xe.${cars ? ` Đã có: ${cars}.` : ''}`,
    }
  }
  return { full: true, text: `Đoàn đã đủ ${team.size} xe${cars ? `: ${cars}` : ''}. Không cần mời thêm.` }
}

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
