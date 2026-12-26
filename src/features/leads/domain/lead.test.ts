import { describe, expect, it } from 'vitest'
import { canSellDirect, cleanLast3, describeMatch, isLast3, STATUS_LABEL } from './lead'

describe('khách CTV', () => {
  it('chỉ nhận đúng 3 chữ số', () => {
    expect(isLast3('456')).toBe(true)
    expect(isLast3('45')).toBe(false)
    expect(isLast3('4567')).toBe(false)
    expect(isLast3('45a')).toBe(false)
  })
  it('gõ lẫn ký tự thì chỉ giữ 3 số đầu tiên gõ', () => {
    expect(cleanLast3('4-5 6 7')).toBe('456')
    expect(cleanLast3('abc')).toBe('')
  })
  it('mô tả thẻ khách giống legacy/spec', () => {
    const text = describeMatch(
      {
        id: 'x',
        createdAt: '',
        customerName: 'Anh Nam',
        phoneMasked: '090****456',
        guests: 4,
        routeCode: 'T02',
        routeName: '60 phút',
        ctvCode: 'NS-08',
        ctvName: 'Trần Linh Đan',
      },
      '08:15',
    )
    expect(text).toBe('Đã đặt ngoài kia · Anh Nam · 4 khách · 60 phút · CTV Trần Linh Đan · 08:15')
  })
  it('chỉ bán thẳng khách chưa mua và chưa vào hàng chờ', () => {
    expect(canSellDirect({ status: 'moi', inWaitlist: false })).toBe(true)
    expect(canSellDirect({ status: 'moi', inWaitlist: true })).toBe(false)
    expect(canSellDirect({ status: 'da_mua', inWaitlist: false })).toBe(false)
  })
  it('nhãn trạng thái', () => {
    expect(STATUS_LABEL.moi).toBe('Chưa tới quầy')
    expect(STATUS_LABEL.da_mua).toBe('Đã mua vé')
  })
})
