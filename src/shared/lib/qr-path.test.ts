import { describe, expect, it } from 'vitest'
import { qrPath } from './qr-path'

describe('qrPath', () => {
  it('tạo ma trận vuông có ô đen', () => {
    const q = qrPath('https://example.com/ve/abc')
    expect(q.size).toBeGreaterThanOrEqual(21)
    expect(q.d.startsWith('M')).toBe(true)
  })
  it('cùng nội dung → cùng mã', () => {
    expect(qrPath('abc').d).toBe(qrPath('abc').d)
  })
})
