import { describe, expect, it } from 'vitest'
import { barWidth, csvCell, deltaPct, deltaText, presetRange, type Report, reportCsv } from './reports'

describe('so sánh kỳ', () => {
  it('% thay đổi', () => {
    expect(deltaPct(150, 100)).toBe(50)
    expect(deltaPct(50, 100)).toBe(-50)
    expect(deltaPct(0, 0)).toBe(0)
    expect(deltaPct(10, 0)).toBeNull()
    expect(deltaText(null)).toBe('mới')
    expect(deltaText(12.5)).toBe('+12.5%')
    expect(deltaText(-3)).toBe('-3%')
  })
  it('độ dài thanh', () => {
    expect(barWidth(50, 100)).toBe(50)
    expect(barWidth(0, 100)).toBe(0)
    expect(barWidth(1, 1000)).toBe(2)
    expect(barWidth(5, 0)).toBe(0)
  })
  it('kỳ', () => {
    expect(presetRange('year', '2026-12-05')).toEqual({ from: '2026-01-01', to: '2026-12-05' })
    expect(presetRange('week', '2026-12-06')).toEqual({ from: '2026-11-30', to: '2026-12-06' })
  })
})

describe('CSV', () => {
  it('chặn công thức Excel', () => {
    expect(csvCell('=1+1')).toBe("'=1+1")
    expect(csvCell('A, B')).toBe('"A, B"')
  })
  it('có BOM và các bảng', () => {
    const k = { revenue: 1, orders: 1, guests: 1, cars: 1, done: 1 }
    const r: Report = {
      from: 'a',
      to: 'b',
      prevFrom: 'c',
      prevTo: 'd',
      cur: k,
      prev: k,
      sources: [{ name: '=x', orders: 1, revenue: 2 }],
      routes: [],
      counters: [],
      ctvs: [],
      cars: [{ name: 'HT-01', trips: 3 }],
      drivers: [],
    }
    const csv = reportCsv(r)
    expect(csv.startsWith('﻿')).toBe(true)
    expect(csv).toContain("'=x")
    expect(csv).toContain('HT-01,3')
  })
})
