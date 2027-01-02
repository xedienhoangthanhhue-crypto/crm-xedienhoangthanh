import { describe, expect, it } from 'vitest'
import { overtimeFee, rangeLabel } from './overtime-rate'

const rates = [
  { fromMin: 6, amount: 30000 },
  { fromMin: 10, amount: 60000 },
  { fromMin: 15, amount: 90000 },
]

describe('overtimeFee', () => {
  it('trễ tới 5 phút không thu', () => {
    expect(overtimeFee(0, rates, 1)).toBe(0)
    expect(overtimeFee(5, rates, 1)).toBe(0)
  })
  it('lấy mức cao nhất đã tới, không phụ thuộc thứ tự bảng', () => {
    expect(overtimeFee(6, rates, 1)).toBe(30000)
    expect(overtimeFee(12, [...rates].reverse(), 1)).toBe(60000)
    expect(overtimeFee(200, rates, 1)).toBe(90000)
  })
  it('gói 30 phút miễn tới 6 phút, gói khác tới 5 phút', () => {
    expect(overtimeFee(6, rates, 1, 30)).toBe(0)
    expect(overtimeFee(7, rates, 1, 30)).toBe(30000)
    expect(overtimeFee(6, rates, 1, 60)).toBe(30000)
    expect(overtimeFee(6, rates, 1, 90)).toBe(30000)
  })
  it('tính theo số xe', () => expect(overtimeFee(12, rates, 2)).toBe(120000))
  it('chưa tải được bảng giá thì không bịa số', () => expect(overtimeFee(12, [], 1)).toBeNull())
})

describe('rangeLabel', () => {
  it('ghi khoảng phút, mức cuối không có trần', () => {
    expect(rangeLabel(rates, 1)).toBe('Trễ 10–14 phút')
    expect(rangeLabel(rates, 2)).toBe('Trễ từ 15 phút')
  })
})
