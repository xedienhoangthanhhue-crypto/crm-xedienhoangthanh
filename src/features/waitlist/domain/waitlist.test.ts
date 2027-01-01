import { describe, expect, it } from 'vitest'
import {
  carsNeeded,
  findInQueue,
  guestsForCars,
  holdSecondsLeft,
  suggestCalls,
  type WaitRow,
  waitedMinutes,
  waitGroups,
} from './waitlist'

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
  groupId: null,
  groupSeq: 1,
  groupSize: 1,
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

describe('findInQueue', () => {
  const mk = (seq: number, guests: number, phone: string, name = ''): WaitRow => ({
    ...row(seq, guests),
    phone,
    name,
  })
  const rows = [mk(2, 3, '090****4555', 'Chị Mai'), mk(5, 8, '098****1234'), mk(7, 1, '', 'Khách Tây áo đỏ')]
  it('tra theo 3-4 số cuối: đứng thứ mấy, trước còn bao nhiêu', () => {
    const r = findInQueue(rows, '1234')
    expect(r).toHaveLength(1)
    expect(r[0]?.position).toBe(2)
    expect(r[0]?.aheadGuests).toBe(3)
    expect(r[0]?.aheadCars).toBe(1)
  })
  it('tra theo số đủ và +84', () => {
    expect(findInQueue(rows, '0905444555')[0]?.row.seq).toBe(2)
    expect(findInQueue(rows, '+84 905 444 555')[0]?.row.seq).toBe(2)
  })
  it('tra theo số thứ tự và tên không dấu', () => {
    expect(findInQueue(rows, '5')[0]?.position).toBe(2)
    expect(findInQueue(rows, 'tay ao do')[0]?.position).toBe(3)
    expect(findInQueue(rows, 'mai')[0]?.position).toBe(1)
  })
  it('không khớp thì rỗng', () => {
    expect(findInQueue(rows, '999')).toHaveLength(0)
    expect(findInQueue(rows, '')).toHaveLength(0)
  })
})

describe('waitGroups', () => {
  it('chỉ đoàn từ 2 xe mới có chữ và màu, các đoàn khác màu nhau', () => {
    const g = (seq: number, groupId: string | null, groupSize: number): WaitRow => ({
      ...row(seq, 7),
      groupId,
      groupSeq: 1,
      groupSize,
    })
    const m = waitGroups([g(1, 'a', 2), g(2, 'a', 2), g(3, null, 1), g(4, 'b', 3)])
    expect([...m.keys()]).toEqual(['a', 'b'])
    expect(m.get('a')?.letter).toBe('A')
    expect(m.get('b')?.letter).toBe('B')
    expect(m.get('a')?.color).not.toBe(m.get('b')?.color)
  })
})

describe('quầy nhập số xe', () => {
  it('số khách = số xe × 7, khớp lại đúng số xe', () => {
    expect(guestsForCars(1)).toBe(7)
    expect(carsNeeded(guestsForCars(14))).toBe(14)
  })
  it('để trống hoặc quá 14 xe thì không tự đoán', () => {
    for (const n of [0, 15, 1.5, Number.NaN]) expect(guestsForCars(n)).toBe(0)
  })
})
