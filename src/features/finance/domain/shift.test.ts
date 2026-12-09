import { describe, expect, it } from 'vitest'
import { gap, moneyInput } from './shift'

describe('chốt ca', () => {
  it('ô tiền tự chấm hàng nghìn, bỏ ký tự lạ', () => {
    expect(moneyInput('1800000')).toBe('1.800.000')
    expect(moneyInput('26.000.000đ')).toBe('26.000.000')
    expect(moneyInput('007')).toBe('7')
    expect(moneyInput('0')).toBe('0')
    expect(moneyInput('')).toBe('')
  })
  it('khớp / thiếu / thừa', () => {
    expect(gap(1200000, 1200000)).toEqual({ kind: 'match', amount: 0 })
    expect(gap(1000000, 1200000)).toEqual({ kind: 'short', amount: 200000 })
    expect(gap(1800000, 1200000)).toEqual({ kind: 'over', amount: 600000 })
  })
})
