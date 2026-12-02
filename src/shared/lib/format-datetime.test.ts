import { describe, expect, it } from 'vitest'
import { formatDateTime } from './format-datetime'

describe('formatDateTime', () => {
  it('đổi UTC sang giờ Việt Nam', () => {
    expect(formatDateTime('2026-01-01T00:30:00Z')).toContain('07:30')
  })
  it('rỗng khi không hợp lệ', () => {
    expect(formatDateTime('abc')).toBe('')
    expect(formatDateTime(null)).toBe('')
  })
})
