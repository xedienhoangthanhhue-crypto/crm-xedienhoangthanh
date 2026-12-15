import { describe, expect, it } from 'vitest'
import { callName, dailyJoke, GREETING, lateMessage, shortName } from './friendly'

describe('shortName', () => {
  it('lấy tên cuối', () => expect(shortName('Mai Xuân An')).toBe('An'))
  it('một từ', () => expect(shortName('Huế')).toBe('Huế'))
  it('rỗng thì gọi là bạn', () => {
    expect(shortName('')).toBe('bạn')
    expect(shortName(null)).toBe('bạn')
  })
})

describe('dailyJoke', () => {
  it('cùng ngày thì cùng câu', () => expect(dailyJoke('2026-12-15')).toBe(dailyJoke('2026-12-15')))
  it('ngày khác thì câu khác', () => expect(dailyJoke('2026-12-15')).not.toBe(dailyJoke('2026-12-16')))
})

describe('GREETING', () => {
  it('luôn chào buổi sáng', () => expect(GREETING).toBe('Chào buổi sáng'))
})

describe('callName', () => {
  it('anh / chị theo giới tính', () => {
    expect(callName('nam', 'Mai Xuân An')).toBe('anh An')
    expect(callName('nu', 'Nguyễn Thị Thiên Thư')).toBe('chị Thư')
  })
  it('chưa biết thì chỉ gọi tên', () => expect(callName(null, 'Hồ Hữu Lâm')).toBe('Lâm'))
  it('không có tên thì gọi bạn', () => expect(callName('nam', '')).toBe('bạn'))
})

describe('lateMessage', () => {
  it('chị', () =>
    expect(lateMessage('nu', 'Nguyễn Thị Thiên Thư', 12)).toBe(
      'Hôm nay chị Thư đi trễ 12 phút nè, nhưng không sao đâu nha, lần sau chị đi sớm hơn nhé 😊',
    ))
  it('anh', () => expect(lateMessage('nam', 'Mai Xuân An', 7)).toContain('lần sau anh đi sớm hơn nhé'))
  it('chưa biết giới tính thì không xưng', () =>
    expect(lateMessage(null, 'Hồ Hữu Lâm', 9)).toBe(
      'Hôm nay Lâm đi trễ 9 phút nè, nhưng không sao đâu nha, lần sau đi sớm hơn nhé 😊',
    ))
})
