import { describe, expect, it } from 'vitest'
import { freeCarsFor, nextUp } from './turn'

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
