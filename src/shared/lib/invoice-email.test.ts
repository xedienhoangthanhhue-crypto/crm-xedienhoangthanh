import { describe, expect, it } from 'vitest'
import { optionalInvoiceEmail } from './invoice-email'

describe('optionalInvoiceEmail', () => {
  it('để trống hoặc không gửi đều được', () => {
    expect(optionalInvoiceEmail.safeParse(undefined).success).toBe(true)
    expect(optionalInvoiceEmail.safeParse('').success).toBe(true)
  })
  it('cắt khoảng trắng đầu cuối', () => {
    expect(optionalInvoiceEmail.parse('  khach@vidu.vn ')).toBe('khach@vidu.vn')
  })
  it('sai định dạng thì báo rõ', () => {
    for (const v of ['khach', 'khach@vidu', 'a b@vidu.vn', '@vidu.vn'])
      expect(optionalInvoiceEmail.safeParse(v).error?.issues[0]?.message).toBe(
        'Email nhận hóa đơn sai định dạng',
      )
  })
})
