import { describe, expect, it } from 'vitest'
import { dailyJoke, greeting, shortName } from './friendly'

describe('shortName', () => {
  it('lấy tên cuối', () => expect(shortName('Mai Xuân An')).toBe('An'))
  it('một từ', () => expect(shortName('Huế')).toBe('Huế'))
  it('rỗng thì gọi là bạn', () => {
    expect(shortName('')).toBe('bạn')
    expect(shortName(null)).toBe('bạn')
  })
})

describe('dailyJoke', () => {
  it('cùng ngày thì cùng câu', () => expect(dailyJoke('2026-12-15')).toBe(dailyJoke('2026-12-15')))
  it('ngày khác thì câu khác', () => expect(dailyJoke('2026-12-15')).not.toBe(dailyJoke('2026-12-16')))
})

describe('greeting', () => {
  it('theo giờ', () => {
    expect(greeting(7)).toBe('Chào buổi sáng')
    expect(greeting(12)).toBe('Chào buổi trưa')
    expect(greeting(15)).toBe('Chào buổi chiều')
    expect(greeting(20)).toBe('Chào buổi tối')
  })
})
