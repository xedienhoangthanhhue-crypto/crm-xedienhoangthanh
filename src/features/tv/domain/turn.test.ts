import { describe, expect, it } from 'vitest'
import { findMatches, freeCarsFor, nextUp } from './turn'

describe('lượt chờ tivi', () => {
  it('xe trống trừ vé đã mua đang chờ', () => {
    expect(freeCarsFor(3, 1)).toBe(2)
    expect(freeCarsFor(1, 4)).toBe(0)
  })
  it('sắp tới lượt theo thứ tự, không nhảy cóc, bỏ người đã gọi', () => {
    const rows = [
      { seq: 1, guests: 3, called: true },
      { seq: 2, guests: 8, called: false },
      { seq: 3, guests: 2, called: false },
    ]
    expect([...nextUp(rows, 2)]).toEqual([2])
    expect([...nextUp(rows, 1)]).toEqual([])
    expect([...nextUp(rows, 3)]).toEqual([2, 3])
  })
})

describe('khách tìm lượt gõ kiểu nào cũng ra', () => {
  const rows = [
    { seq: 1, last3: '727', mask: '0352***727' },
    { seq: 2, last3: '727', mask: '0905***727' },
    { seq: 3, last3: '999', mask: '0999***999' },
  ]
  it('số thứ tự', () => expect(findMatches(rows, '3').map((r) => r.seq)).toEqual([3]))
  it('3 số cuối trùng ra cả hai', () => expect(findMatches(rows, '727').map((r) => r.seq)).toEqual([1, 2]))
  it('số che gõ cả dấu sao', () => expect(findMatches(rows, '0352***727').map((r) => r.seq)).toEqual([1]))
  it('đủ 10 số hoặc +84', () => {
    expect(findMatches(rows, '0905787727').map((r) => r.seq)).toEqual([2])
    expect(findMatches(rows, '+84 352 314 727').map((r) => r.seq)).toEqual([1])
  })
  it('không khớp hoặc quá ngắn', () => {
    expect(findMatches(rows, '12')).toEqual([])
    expect(findMatches(rows, '99999')).toEqual([])
    expect(findMatches(rows, '7277')).toEqual([])
    expect(findMatches(rows, '0111314555')).toEqual([])
  })
})
