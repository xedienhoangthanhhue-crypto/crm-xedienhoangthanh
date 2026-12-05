/** Báo cáo CTV & hoa hồng. Thuần (AGENTS 3). Số tiền do máy chủ tính; ở đây chỉ tổng hợp hiển thị và xuất file. */

export type CtvRow = {
  code: string
  name: string
  active: boolean
  rate: number
  leads: number
  bought: number
  orders: number
  cars: number
  revenue: number
  done: number
  commission: number
  pendingCommission: number
}

export type CtvReport = { from: string; to: string; scope: 'all' | 'own'; rows: CtvRow[] }

export type Preset = 'today' | 'week' | 'month'

const pad = (n: number) => String(n).padStart(2, '0')
const fmt = (d: Date) => `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`
const parse = (s: string) => new Date(`${s}T00:00:00Z`)

/** Khoảng ngày (yyyy-mm-dd) của ngày / tuần (thứ Hai→Chủ nhật tới hôm nay) / tháng, tính từ `today` giờ VN. */
export function presetRange(preset: Preset, today: string): { from: string; to: string } {
  const d = parse(today)
  if (preset === 'today') return { from: today, to: today }
  if (preset === 'month') return { from: `${today.slice(0, 7)}-01`, to: today }
  const back = (d.getUTCDay() + 6) % 7
  return { from: fmt(new Date(d.getTime() - back * 86_400_000)), to: today }
}

/** Tỉ lệ chuyển đổi % = khách đã mua / khách CTV ghi. Không có khách → null. */
export const conversion = (r: Pick<CtvRow, 'leads' | 'bought'>): number | null =>
  r.leads > 0 ? Math.round((r.bought * 1000) / r.leads) / 10 : null

export function totals(rows: CtvRow[]) {
  const sum = (k: keyof Omit<CtvRow, 'code' | 'name' | 'active' | 'rate'>) =>
    rows.reduce((s, r) => s + r[k], 0)
  const leads = sum('leads')
  const bought = sum('bought')
  return {
    leads,
    bought,
    orders: sum('orders'),
    cars: sum('cars'),
    revenue: sum('revenue'),
    commission: sum('commission'),
    pendingCommission: sum('pendingCommission'),
    conversion: conversion({ leads, bought }),
  }
}

const csvCell = (v: string | number | null): string => {
  let s = v === null ? '' : String(v)
  if (/^[=+\-@\t\r]/.test(s)) s = `'${s}`
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s
}

/** CSV mở được bằng Excel (BOM UTF-8). */
export function reportCsv(rep: CtvReport): string {
  const head = [
    'Ma CTV',
    'Ho ten',
    'Khach ghi',
    'Khach mua',
    'Chuyen doi %',
    'Don',
    'Xe',
    'Doanh thu',
    'Hoa hong da chot',
    'Hoa hong du kien',
  ]
  const t = totals(rep.rows)
  const lines: (string | number | null)[][] = [
    [`Bao cao CTV ${rep.from} den ${rep.to}`],
    head,
    ...rep.rows.map((r) => [
      r.code,
      r.name,
      r.leads,
      r.bought,
      conversion(r),
      r.orders,
      r.cars,
      r.revenue,
      r.commission,
      r.pendingCommission,
    ]),
    [
      'Tong',
      '',
      t.leads,
      t.bought,
      t.conversion,
      t.orders,
      t.cars,
      t.revenue,
      t.commission,
      t.pendingCommission,
    ],
  ]
  return `﻿${lines.map((l) => l.map(csvCell).join(',')).join('\r\n')}`
}
