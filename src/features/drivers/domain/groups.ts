import type { WaitingTicket } from './driver'

/** Màu cho từng đoàn nhiều xe (viết đủ tên lớp để Tailwind nhận ra). */
export const GROUP_COLORS = [
  {
    card: 'bg-violet-100 border-violet-500',
    stripe: 'border-l-violet-600',
    badge: 'bg-violet-600 text-white',
  },
  { card: 'bg-sky-100 border-sky-500', stripe: 'border-l-sky-600', badge: 'bg-sky-600 text-white' },
  {
    card: 'bg-emerald-100 border-emerald-500',
    stripe: 'border-l-emerald-600',
    badge: 'bg-emerald-600 text-white',
  },
  {
    card: 'bg-fuchsia-100 border-fuchsia-500',
    stripe: 'border-l-fuchsia-600',
    badge: 'bg-fuchsia-600 text-white',
  },
  {
    card: 'bg-orange-100 border-orange-500',
    stripe: 'border-l-orange-600',
    badge: 'bg-orange-600 text-white',
  },
  { card: 'bg-cyan-100 border-cyan-500', stripe: 'border-l-cyan-600', badge: 'bg-cyan-600 text-white' },
] as const

export type GroupInfo = {
  letter: string
  color: (typeof GROUP_COLORS)[number]
  size: number
  waiting: number
}

/** Đoàn từ 2 xe trở lên: gán chữ (A, B, C…) và màu theo thứ tự xuất hiện trong danh sách. Vé lẻ không có. */
export function groupInfos(tickets: readonly WaitingTicket[]): Map<string, GroupInfo> {
  const waiting = new Map<string, number>()
  const size = new Map<string, number>()
  for (const t of tickets) {
    if (!t.groupId || !t.groupSize || t.groupSize < 2) continue
    waiting.set(t.groupId, (waiting.get(t.groupId) ?? 0) + 1)
    size.set(t.groupId, t.groupSize)
  }
  const res = new Map<string, GroupInfo>()
  let i = 0
  for (const t of tickets) {
    if (!t.groupId || !size.has(t.groupId) || res.has(t.groupId)) continue
    res.set(t.groupId, {
      letter: String.fromCharCode(65 + (i % 26)),
      color: GROUP_COLORS[i % GROUP_COLORS.length] as (typeof GROUP_COLORS)[number],
      size: size.get(t.groupId) ?? 0,
      waiting: waiting.get(t.groupId) ?? 0,
    })
    i++
  }
  return res
}
