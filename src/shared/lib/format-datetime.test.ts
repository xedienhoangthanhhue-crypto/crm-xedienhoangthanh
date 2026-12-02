import { describe, expect, it } from 'vitest'
import { formatDateTime, formatTimeDate } from './format-datetime'

describe('formatDateTime', () => {
  it('đổi UTC sang giờ Việt Nam', () => {
    expect(formatDateTime('2026-01-01T00:30:00Z')).toContain('07:30')
  })
  it('rỗng khi không hợp lệ', () => {
    expect(formatDateTime('abc')).toBe('')
    expect(formatDateTime(null)).toBe('')
  })
})

describe('formatTimeDate', () => {
  it('giờ Việt Nam, dạng HH:mm dd/MM/yyyy, nửa đêm là 00 chứ không phải 24', () => {
    expect(formatTimeDate('2026-12-02T03:05:00Z')).toBe('10:05 02/12/2026')
    expect(formatTimeDate('2026-12-02T17:05:00Z')).toBe('00:05 03/12/2026')
    expect(formatTimeDate(null)).toBe('')
  })
})
