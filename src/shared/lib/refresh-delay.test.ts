import { describe, expect, it } from 'vitest'
import { MIN_GAP_MS, nextRefreshDelay } from './refresh-delay'

describe('nextRefreshDelay — chống 25 máy tải lại cùng lúc', () => {
  it('chờ ngẫu nhiên trong khoảng cho trước', () => {
    expect(nextRefreshDelay(100_000, 0, 500, 3000, 0)).toBe(500)
    expect(nextRefreshDelay(100_000, 0, 500, 3000, 1)).toBe(3000)
    expect(nextRefreshDelay(100_000, 0, 500, 3000, 0.5)).toBe(1750)
  })
  it('vừa tải xong thì đợi đủ 5 giây', () => {
    expect(nextRefreshDelay(1_000, 0, 500, 3000, 0)).toBe(MIN_GAP_MS - 1_000)
    expect(nextRefreshDelay(0, 0, 0, 0, 0)).toBe(MIN_GAP_MS)
  })
  it('các máy lệch nhau theo số ngẫu nhiên', () => {
    const a = nextRefreshDelay(60_000, 0, 500, 3000, 0.1)
    const b = nextRefreshDelay(60_000, 0, 500, 3000, 0.9)
    expect(b - a).toBe(2000)
  })
})
