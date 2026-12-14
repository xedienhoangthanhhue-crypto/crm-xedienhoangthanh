import { describe, expect, it } from 'vitest'
import { carsNeeded, holdSecondsLeft, suggestCalls, type WaitRow, waitedMinutes } from './waitlist'

const row = (seq: number, guests: number, status: WaitRow['status'] = 'cho'): WaitRow => ({
  id: `id${seq}`,
  seq,
  name: '',
  phone: '090****1234',
  guests,
  vehicles: carsNeeded(guests),
  status,
  createdAt: '2026-12-11T01:00:00Z',
  calledAt: null,
  holdUntil: null,
  note: '',
  isForeign: false,
  routeName: '',
  ctvName: '',
})

describe('hàng chờ đăng ký', () => {
  it('7 khách 1 xe, 8 khách 2 xe', () => {
    expect(carsNeeded(7)).toBe(1)
    expect(carsNeeded(8)).toBe(2)
  })
  it('gợi ý gọi theo thứ tự tới khi hết xe', () => {
    expect(suggestCalls(2, [row(1, 3), row(2, 5), row(3, 2)])).toEqual([1, 2])
  })
  it('không nhảy cóc qua người đứng trước cần nhiều xe', () => {
    expect(suggestCalls(1, [row(1, 10), row(2, 2)])).toEqual([])
  })
  it('bỏ qua người đã gọi, không có xe thì không gợi ý', () => {
    expect(suggestCalls(1, [row(1, 3, 'da_goi'), row(2, 3)])).toEqual([2])
    expect(suggestCalls(0, [row(1, 3)])).toEqual([])
  })
  it('phút chờ và giây giữ chỗ không âm', () => {
    expect(waitedMinutes('2026-12-11T01:00:00Z', '2026-12-11T01:07:30Z')).toBe(7)
    expect(waitedMinutes('2026-12-11T02:00:00Z', '2026-12-11T01:00:00Z')).toBe(0)
    expect(holdSecondsLeft('2026-12-11T01:10:00Z', '2026-12-11T01:09:00Z')).toBe(60)
    expect(holdSecondsLeft('2026-12-11T01:00:00Z', '2026-12-11T01:09:00Z')).toBe(0)
    expect(holdSecondsLeft(null, '2026-12-11T01:09:00Z')).toBe(0)
  })
})
