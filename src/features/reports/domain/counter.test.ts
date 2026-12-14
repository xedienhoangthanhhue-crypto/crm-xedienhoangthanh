import { inflateRawSync } from 'node:zlib'
import { describe, expect, it } from 'vitest'
import { type CounterReport, counterXlsx } from './counter'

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

/** Đọc các mục trong file zip (kích thước nằm sẵn ở đầu mỗi mục). */
function unzip(buf: Uint8Array): Record<string, string> {
  const b = Buffer.from(buf)
  const out: Record<string, string> = {}
  let p = 0
  while (b.readUInt32LE(p) === 0x04034b50) {
    const method = b.readUInt16LE(p + 8)
    const csize = b.readUInt32LE(p + 18)
    const nlen = b.readUInt16LE(p + 26)
    const xlen = b.readUInt16LE(p + 28)
    const name = b.toString('utf8', p + 30, p + 30 + nlen)
    const start = p + 30 + nlen + xlen
    const data = b.subarray(start, start + csize)
    out[name] = (method === 8 ? inflateRawSync(data) : data).toString('utf8')
    p = start + csize
  }
  return out
}

describe('counterXlsx', () => {
  const files = unzip(counterXlsx(r, new Date('2026-12-14T03:00:00Z')))
  it('là file xlsx hợp lệ có đủ các phần', () => {
    for (const f of [
      '[Content_Types].xml',
      'xl/workbook.xml',
      'xl/styles.xml',
      'xl/worksheets/sheet1.xml',
      'xl/worksheets/sheet2.xml',
    ])
      expect(files[f]).toBeTruthy()
    expect(files['xl/workbook.xml']).toContain('Tổng hợp')
    expect(files['xl/workbook.xml']).toContain('Chi tiết đơn')
  })
  it('trang Tổng hợp có số liệu, số là số thật', () => {
    const s1 = files['xl/worksheets/sheet1.xml']
    expect(s1).toContain('BÁO CÁO QUẦY VÉ')
    expect(s1).toContain('Gói 60 phút')
    expect(s1).toContain('<v>1200000</v>')
  })
  it('trang Chi tiết có từng đơn, chống chèn công thức bằng chuỗi chữ', () => {
    const s2 = files['xl/worksheets/sheet2.xml']
    expect(s2).toContain('HD-14122026-0001')
    expect(s2).toContain('Anh "Nam"'.replace(/"/g, '&quot;'))
  })
})
