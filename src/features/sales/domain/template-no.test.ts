import { describe, expect, it } from 'vitest'
import { templateNo } from './receipt'

describe('templateNo', () => {
  it('chỉ lấy số đầu của mẫu hóa đơn', () => {
    expect(templateNo('5/001')).toBe('5')
    expect(templateNo('5')).toBe('5')
    expect(templateNo(' 1/001 ')).toBe('1')
    expect(templateNo('')).toBe('')
  })
})
