import { describe, expect, it } from 'vitest'
import { type CtvRow, conversion, presetRange, reportCsv, totals } from './commission'

const row = (over: Partial<CtvRow> = {}): CtvRow => ({
  code: 'NS-1',
  name: 'An',
  active: true,
  rate: 5000,
  leads: 10,
  bought: 4,
  orders: 4,
  cars: 6,
  revenue: 1_800_000,
  done: 3,
  commission: 20000,
  pendingCommission: 10000,
  ...over,
})

describe('kỳ báo cáo', () => {
  it('tuần bắt đầu thứ Hai', () => {
    expect(presetRange('week', '2026-12-05')).toEqual({ from: '2026-11-30', to: '2026-12-05' }) // thứ Bảy
    expect(presetRange('week', '2026-11-30')).toEqual({ from: '2026-11-30', to: '2026-11-30' })
    expect(presetRange('week', '2026-12-06')).toEqual({ from: '2026-11-30', to: '2026-12-06' }) // Chủ nhật
  })
  it('tháng và ngày', () => {
    expect(presetRange('month', '2026-12-05')).toEqual({ from: '2026-12-01', to: '2026-12-05' })
    expect(presetRange('today', '2026-12-05')).toEqual({ from: '2026-12-05', to: '2026-12-05' })
  })
})

describe('tổng hợp', () => {
  it('tỉ lệ chuyển đổi', () => {
    expect(conversion(row())).toBe(40)
    expect(conversion(row({ leads: 0, bought: 0 }))).toBeNull()
    expect(conversion(row({ leads: 3, bought: 1 }))).toBe(33.3)
  })
  it('tổng các dòng', () => {
    const t = totals([row(), row({ code: 'NS-2', leads: 0, bought: 0, commission: 5000 })])
    expect(t.leads).toBe(10)
    expect(t.commission).toBe(25000)
    expect(t.conversion).toBe(40)
  })
  it('CSV có BOM, tổng và ô có dấu phẩy được bọc', () => {
    const csv = reportCsv({
      from: '2026-12-01',
      to: '2026-12-05',
      scope: 'all',
      rows: [row({ name: 'An, B' })],
    })
    expect(csv.startsWith('﻿')).toBe(true)
    expect(csv).toContain('"An, B"')
    expect(csv).toContain('Tong')
  })
})
