import { describe, expect, it } from 'vitest'
import { normalizePhone } from './phone'

describe('normalizePhone', () => {
  it('bỏ ký tự không phải số', () => expect(normalizePhone('0905 123-456')).toBe('0905123456'))
  it('đổi 84 thành 0', () => expect(normalizePhone('+84905123456')).toBe('0905123456'))
  it('giữ nguyên số ngắn bắt đầu 84', () => expect(normalizePhone('84123')).toBe('84123'))
  it('rỗng khi null', () => expect(normalizePhone(null)).toBe(''))
})
