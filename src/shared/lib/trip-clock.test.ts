import { describe, expect, it } from 'vitest'
import { tripClock } from './trip-clock'

const START = '2026-12-26T01:00:00.250Z'
const at = (min: number, sec = 0) => Date.parse(START) + (min * 60 + sec) * 1000
const left = (min: number, sec = 0) => tripClock(START, 60, at(min, sec)).left

describe('đồng hồ chuyến', () => {
  it('vừa quét vé: còn đủ 60 phút, hết trọn phút đầu mới xuống 59', () => {
    expect([left(0), left(0, 1), left(0, 59), left(1), left(1, 1)]).toEqual([60, 60, 60, 59, 59])
  })
  it('cuối gói: đủ 60 phút mới hết giờ', () => {
    expect([left(59), left(59, 59), left(60), left(60, 1)]).toEqual([1, 1, 0, -1])
  })
  it('quá giờ khớp cách máy chủ tính bù giờ: ceil(phút đã chạy) − phút của gói', () => {
    for (const [m, s] of [
      [60, 1],
      [65, 0],
      [65, 1],
      [70, 0],
      [72, 30],
      [90, 0],
    ] as const)
      expect(left(m, s)).toBe(60 - Math.ceil(m + s / 60))
  })
  it('số giây: chạy từ 60:00, quá giờ thì âm và khớp số phút tính tiền', () => {
    const sec = (min: number, s = 0) => tripClock(START, 60, at(min, s)).leftSec
    expect([sec(0), sec(0, 1), sec(59, 59), sec(60), sec(60, 1), sec(65), sec(65, 1)]).toEqual([
      3600, 3599, 1, 0, -1, -300, -301,
    ])
    for (const s of [3601, 3900, 3901, 4200, 4201])
      expect(Math.ceil(-(sec(0, s) ?? 0) / 60)).toBe(-(left(0, s) ?? 0))
  })
  it('đã chạy + còn lại luôn bằng số phút của gói', () => {
    for (const s of [0, 1, 61, 3599, 3601, 4321]) {
      const c = tripClock(START, 60, at(0, s))
      expect(c.ran + (c.left ?? 0)).toBe(60)
    }
  })
  it('đồng hồ máy chạy chậm hơn máy chủ: không vượt quá số phút của gói', () => {
    expect(tripClock(START, 60, at(0, -20))).toEqual({ ran: 0, left: 60, leftSec: 3600 })
  })
  it('gói không tính giờ / chưa đón khách', () => {
    expect(tripClock(START, null, at(12, 30))).toEqual({ ran: 12, left: null, leftSec: null })
    expect(tripClock(START, 0, at(3))).toEqual({ ran: 3, left: null, leftSec: null })
    expect(tripClock(null, 60, at(5))).toEqual({ ran: 0, left: null, leftSec: null })
  })
})
