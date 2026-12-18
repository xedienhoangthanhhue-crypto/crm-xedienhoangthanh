import { describe, expect, it } from 'vitest'
import { GEO_DENIED, GEO_TIMEOUT, GEO_UNAVAILABLE, geoErrorMessage, isInAppBrowser } from './geo'

describe('định vị', () => {
  it('nhận ra trình duyệt trong Zalo / Facebook', () => {
    expect(isInAppBrowser('Mozilla/5.0 (iPhone) Zalo/12.3')).toBe(true)
    expect(isInAppBrowser('Mozilla/5.0 [FBAN/FBIOS;FBAV/450]')).toBe(true)
    expect(isInAppBrowser('Mozilla/5.0 (Linux; Android 14) Chrome/120 Mobile Safari/537.36')).toBe(false)
  })
  it('mỗi nguyên nhân một câu riêng, đúng cách xử lý', () => {
    expect(geoErrorMessage(GEO_DENIED, false)).toContain('Cho phép')
    expect(geoErrorMessage(GEO_TIMEOUT, false)).toContain('quá lâu')
    expect(geoErrorMessage(GEO_UNAVAILABLE, false)).toContain('chưa có tín hiệu')
  })
  it('trong Zalo: dặn mở bằng Chrome/Safari bất kể mã lỗi', () => {
    expect(geoErrorMessage(GEO_DENIED, true)).toContain('Mở bằng Chrome')
    expect(geoErrorMessage(GEO_TIMEOUT, true)).toContain('Mở bằng Chrome')
  })
})
