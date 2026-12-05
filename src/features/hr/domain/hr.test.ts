import { describe, expect, it } from 'vitest'
import { type AttDay, attStatus, csvCell, priceOk, staffPhoneOk, statusText } from './hr'

const d = (over: Partial<AttDay> = {}): AttDay => ({
  code: 'NS-1',
  name: 'An',
  role: 'lai_xe',
  team: '',
  vao: '2026-12-05T00:40:00Z',
  ra: null,
  place: 'Bãi',
  distanceM: 20,
  lateMin: 0,
  ...over,
})

describe('chấm công', () => {
  it('trạng thái đúng giờ / trễ / chưa', () => {
    expect(attStatus(d())).toBe('dung_gio')
    expect(statusText(d({ lateMin: 12 }))).toBe('Trễ 12 phút')
    expect(statusText(d({ vao: null }))).toBe('Chưa điểm danh')
  })
  it('CSV chặn công thức Excel', () => {
    expect(csvCell('=HYPERLINK("x")')).toBe(`"'=HYPERLINK(""x"")"`)
    expect(csvCell('+84')).toBe("'+84")
    expect(csvCell('An, B')).toBe('"An, B"')
    expect(csvCell(5)).toBe('5')
  })
})

describe('kiểm dữ liệu', () => {
  it('SĐT', () => {
    expect(staffPhoneOk('+84 912 000 111')).toBe(true)
    expect(staffPhoneOk('0912000111')).toBe(true)
    expect(staffPhoneOk('123')).toBe(false)
  })
  it('giá bội số 1.000đ', () => {
    expect(priceOk(320000)).toBe(true)
    expect(priceOk(320500)).toBe(false)
    expect(priceOk(-1000)).toBe(false)
  })
})
