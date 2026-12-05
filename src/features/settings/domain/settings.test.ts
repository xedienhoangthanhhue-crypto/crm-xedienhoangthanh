import { describe, expect, it } from 'vitest'
import { permResult, qrPreviewUrl, starsText, summarizeChange } from './settings'

describe('kết quả quyền', () => {
  it('theo vai trò / cho phép riêng / cấm riêng', () => {
    expect(permResult('a.b', ['a.b'], undefined)).toEqual({ allowed: true, why: 'Theo vai trò' })
    expect(permResult('a.b', [], undefined)).toEqual({ allowed: false, why: 'Không có' })
    expect(permResult('a.b', [], 'allow').allowed).toBe(true)
    expect(permResult('a.b', ['a.b'], 'deny').allowed).toBe(false)
  })
})
describe('QR xem thử', () => {
  it('chỉ tạo URL khi số tài khoản hợp lệ', () => {
    expect(qrPreviewUrl({ bankCode: 'BIDV', acc: '12', name: 'A' })).toBe('')
    expect(qrPreviewUrl({ bankCode: 'BIDV', acc: '123456789', name: 'CTY A' })).toContain('BIDV-123456789')
  })
})
describe('nhật ký / sao', () => {
  it('tóm tắt thay đổi', () => {
    expect(summarizeChange({ price: 1 }, { price: 2 })).toBe('price: 1 → 2')
    expect(summarizeChange(null, null)).toBe('')
  })
  it('sao', () => {
    expect(starsText(3)).toBe('★★★☆☆')
    expect(starsText(null)).toBe('')
  })
})
