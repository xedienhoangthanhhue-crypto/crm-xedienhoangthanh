import { describe, expect, it } from 'vitest'
import { phoneToEmail } from './login-email'

describe('phoneToEmail', () => {
  it('chuẩn hoá SĐT trước khi ghép', () => {
    expect(phoneToEmail('+84 905 123 456', 'example.test')).toBe('0905123456@example.test')
  })
})
