import { describe, expect, it } from 'vitest'
import type { WaitingTicket } from './driver'
import { groupInfos } from './groups'

const t = (code: string, groupId: string | null, size: number | null): WaitingTicket => ({
  code,
  customer: '',
  guests: 2,
  routeName: 'T',
  pickup: 'Q',
  createdAt: '2026-12-14T02:00:00Z',
  phone: '',
  groupSeq: 1,
  groupSize: size,
  groupId,
})

describe('màu theo đoàn', () => {
  it('vé lẻ và đoàn 1 xe không có màu', () => {
    expect(groupInfos([t('a', 'g1', 1), t('b', null, null)]).size).toBe(0)
  })
  it('hai đoàn khác chữ, khác màu; cùng đoàn cùng màu', () => {
    const m = groupInfos([t('a', 'g1', 3), t('b', 'g1', 3), t('c', 'g2', 2), t('d', 'g1', 3)])
    expect(m.size).toBe(2)
    expect(m.get('g1')?.letter).toBe('A')
    expect(m.get('g2')?.letter).toBe('B')
    expect(m.get('g1')?.color).not.toBe(m.get('g2')?.color)
    expect(m.get('g1')?.waiting).toBe(3)
    expect(m.get('g2')?.waiting).toBe(1)
  })
})
