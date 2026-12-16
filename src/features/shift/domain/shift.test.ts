import { describe, expect, it } from 'vitest'
import { type Person, personStatus, sortPeople, summarize } from './shift'

const base: Person = {
  code: 'x',
  name: 'A',
  role: 'lai_xe',
  team: null,
  vao: null,
  ra: null,
  lastKind: null,
  place: null,
  lateMin: 0,
  car: null,
  state: null,
  trips: 0,
}
const p = (o: Partial<Person>): Person => ({ ...base, ...o })
const IN = '2026-12-13T01:00:00Z'

describe('personStatus', () => {
  it('chưa điểm danh', () => expect(personStatus(p({}))).toBe('vang'))
  it('chưa vào ca nhưng đã ra ca thì hiện đã ra ca', () =>
    expect(personStatus(p({ ra: '2026-12-15T10:00:00Z', lastKind: 'ra' }))).toBe('da_ve'))
  it('đang chạy / chờ / nghỉ', () => {
    expect(personStatus(p({ vao: IN, lastKind: 'vao', state: 'dang_chay' }))).toBe('chay')
    expect(personStatus(p({ vao: IN, lastKind: 'vao', state: 'cho', car: '05' }))).toBe('cho')
    // đã nhận xe, chưa chở khách (state nghi) = sẵn sàng, không phải tạm nghỉ
    expect(personStatus(p({ vao: IN, lastKind: 'vao', state: 'nghi', car: '05' }))).toBe('cho')
    // chưa nhận xe thì chỉ là đang trong ca
    expect(personStatus(p({ vao: IN, lastKind: 'vao', state: 'nghi', car: null }))).toBe('trong_ca')
    expect(personStatus(p({ vao: IN, lastKind: 'vao', state: 'tam_nghi' }))).toBe('nghi')
  })
  it('ra ca hoặc tan ca', () => {
    expect(personStatus(p({ vao: IN, ra: IN, lastKind: 'ra', state: 'cho' }))).toBe('da_ve')
    expect(personStatus(p({ vao: IN, lastKind: 'vao', state: 'tan_ca' }))).toBe('da_ve')
  })
  it('bán vé đã vào ca thì "đang trong ca"', () =>
    expect(personStatus(p({ role: 'ban_ve', vao: IN, lastKind: 'vao' }))).toBe('trong_ca'))
})

describe('summarize', () => {
  const people = [
    p({ code: '1', vao: IN, lastKind: 'vao', state: 'dang_chay', car: '03', trips: 2, lateMin: 10 }),
    p({ code: '2', vao: IN, lastKind: 'vao', state: 'cho', car: '05', trips: 1 }),
    p({ code: '3', vao: IN, ra: IN, lastKind: 'ra', car: '07' }),
    p({ code: '4' }),
    p({ code: '5', role: 'ban_ve', vao: IN, lastKind: 'vao' }),
    p({ code: '6', role: 'ban_ve' }),
    p({ code: '7', role: 'ky_thuat', vao: IN, lastKind: 'vao' }),
    p({ code: '8', role: 'ky_thuat' }),
  ]
  it('đếm đúng', () => {
    const s = summarize(people)
    expect(s.expected).toBe(8)
    expect(s.present).toBe(5)
    expect(s.inShift).toBe(4)
    expect(s.left).toBe(1)
    expect(s.absent).toBe(3)
    expect(s.late).toBe(1)
    expect(s.trips).toBe(3)
    expect(s.drivers).toEqual({ present: 3, expected: 4, running: 1, waiting: 1, resting: 0, carsInUse: 2 })
    expect(s.counters).toEqual({ present: 1, expected: 2 })
    expect(s.tech).toEqual({ present: 1, expected: 2 })
  })
  it('xe của người đã ra ca không tính là đang dùng', () =>
    expect(summarize([people[2] as Person]).drivers.carsInUse).toBe(0))
})

describe('sortPeople', () => {
  it('đang chạy trước, chưa điểm danh cuối', () => {
    const list = sortPeople([
      p({ name: 'B' }),
      p({ name: 'C', vao: IN, lastKind: 'vao', state: 'cho' }),
      p({ name: 'A', vao: IN, lastKind: 'vao', state: 'dang_chay' }),
    ])
    expect(list.map((x) => x.name)).toEqual(['A', 'C', 'B'])
  })
})
