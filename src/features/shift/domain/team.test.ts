import { describe, expect, it } from 'vitest'
import { teamRange, teamTotals } from './team'

describe('teamTotals', () => {
  it('cộng chuyến, khách và doanh thu của cả tổ', () => {
    const m = (trips: number, revenue: number) => ({
      code: 'x',
      name: 'x',
      leader: false,
      trips,
      running: 1,
      guests: trips * 3,
      revenue,
    })
    expect(teamTotals([m(2, 1_000_000), m(1, 500_000)])).toEqual({
      trips: 3,
      running: 2,
      guests: 9,
      revenue: 1_500_000,
    })
  })
  it('tổ rỗng thì bằng 0', () => {
    expect(teamTotals([])).toEqual({ trips: 0, running: 0, guests: 0, revenue: 0 })
  })
})

describe('teamRange', () => {
  it('hôm nay một ngày', () => {
    expect(teamRange('today', '2026-12-15')).toEqual({ from: '2026-12-15', to: '2026-12-15' })
  })
  it('tuần bắt đầu thứ Hai (15/12/2026 là thứ Ba)', () => {
    expect(teamRange('week', '2026-12-15')).toEqual({ from: '2026-12-14', to: '2026-12-15' })
  })
  it('tháng từ mùng 1', () => {
    expect(teamRange('month', '2026-12-15')).toEqual({ from: '2026-12-01', to: '2026-12-15' })
  })
})
