import { describe, expect, it } from 'vitest'
import { type CounterReport, counterCsv } from './counter'

const r: CounterReport = {
  from: '2026-12-14',
  to: '2026-12-14',
  summary: {
    orders: 2,
    guests: 16,
    cars: 3,
    amount: 1200000,
    cash: 800000,
    transfer: 400000,
    overtimeAmount: 0,
    done: 1,
    running: 1,
    waiting: 0,
    cancelled: 1,
    cancelledAmount: 400000,
  },
  routes: [{ name: 'Gói 60 phút', code: 'T02', orders: 2, guests: 16, cars: 3, amount: 1200000 }],
  payments: [{ name: 'Tiền mặt', orders: 1, amount: 800000 }],
  counters: [],
  sources: [],
  rows: [
    {
      code: 'HD-14122026-0001',
      createdAt: '2026-12-14T03:00:00Z',
      counter: 'Cửa Hiển Nhơn',
      seller: 'An',
      route: 'Gói 60 phút',
      guests: 14,
      cars: 2,
      amount: 800000,
      payment: 'Tiền mặt',
      status: 'Hoàn tất',
      source: 'CTV',
      ctv: '=cmd',
      customer: 'Anh "Nam"',
      phone: '090****456',
      vehicles: '03, 05',
      drivers: 'Bình',
      startedAt: '',
      endedAt: '',
      overtimeMin: 0,
      overtimeAmount: 0,
      reconciled: false,
      note: '',
    },
  ],
  rowsTotal: 1,
  rowsLimit: 500,
}

describe('counterCsv', () => {
  const csv = counterCsv(r)
  it('có BOM và đủ phần số liệu', () => {
    expect(csv.startsWith('﻿')).toBe(true)
    expect(csv).toContain('Số xe đi,3')
    expect(csv).toContain('Tổng tiền vé (đ),1200000')
    expect(csv).toContain('Gói 60 phút,2,16,3,1200000')
  })
  it('chi tiết từng đơn, giờ bán theo giờ Việt Nam, chống chèn công thức', () => {
    expect(csv).toContain('HD-14122026-0001,10:00 14/12/2026')
    expect(csv).toContain("'=cmd")
    expect(csv).toContain('"Anh ""Nam"""')
  })
})
