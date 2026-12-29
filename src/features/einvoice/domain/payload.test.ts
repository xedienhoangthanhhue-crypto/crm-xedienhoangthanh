import { describe, expect, it } from 'vitest'
import { buildInvoice, type InvoiceInput, type InvoiceLine, splitGross } from './payload'

const base = (lines: InvoiceLine[], vat = 8): InvoiceInput => ({
  uuid: 'u-1234567890',
  vat,
  templateCode: '1/001',
  series: 'C26THT',
  invoiceType: '1',
  seller: { taxCode: '0100109106', name: 'Bên bán', address: 'Huế' },
  buyer: { company: 'Công ty A', taxCode: '0100109107', address: 'Huế', email: null },
  lines,
})
const line = (code: string, ticket: number, overtime = 0, method = 'Tiền mặt'): InvoiceLine => ({
  orderCode: code,
  routeName: 'Gói 1',
  ticket,
  overtime,
  method,
})

describe('splitGross', () => {
  it('vé 300.000đ thuế 8% → trước thuế 277.778, thuế 22.222', () => {
    expect(splitGross(300000, 8)).toEqual({ net: 277778, tax: 22222 })
  })
  it('net + tax luôn bằng gross', () => {
    for (const g of [1000, 99999, 123457, 450000, 7])
      for (const v of [0, 5, 8, 10]) {
        const s = splitGross(g, v)
        expect(s.net + s.tax).toBe(g)
      }
  })
})

describe('buildInvoice', () => {
  it('tổng bằng đúng tổng tiền thu, nhiều mức giá', () => {
    const lines = [line('A', 300000), line('B', 450000), line('C', 123457)]
    const r = buildInvoice(base(lines))
    expect(r.total).toBe(300000 + 450000 + 123457)
    expect(r.before + r.tax).toBe(r.total)
    expect(r.payload.summarizeInfo.totalAmountWithTax).toBe(r.total)
  })
  it('mỗi dòng: tiền thuế lệch tối đa 1đ so với net × thuế suất', () => {
    const r = buildInvoice(base([line('A', 300000), line('B', 99999), line('C', 12345)]))
    for (const it of r.payload.itemInfo)
      expect(
        Math.abs(it.taxAmount - Math.round((it.itemTotalAmountWithoutTax * 8) / 100)),
      ).toBeLessThanOrEqual(1)
  })
  it('đoàn 10 xe → 10 dòng, 1 xe → 1 dòng', () => {
    expect(
      buildInvoice(base(Array.from({ length: 10 }, (_, k) => line(`X${k}`, 300000)))).payload.itemInfo,
    ).toHaveLength(10)
    expect(buildInvoice(base([line('A', 300000)])).payload.itemInfo).toHaveLength(1)
  })
  it('hóa đơn bù giờ riêng (0124): chỉ một dòng, tên theo bảng mức, không có dòng tiền vé 0đ', () => {
    const name = 'Phí phụ trội thời gian sử dụng xe điện (10 phút)'
    const r = buildInvoice(base([{ ...line('A', 0, 60000), overtimeMin: 12, overtimeName: name }]))
    expect(r.payload.itemInfo.map((x) => x.itemName)).toEqual([name])
    expect(r.total).toBe(60000)
  })
  it('có bù giờ thì thêm dòng riêng, tổng vẫn khớp', () => {
    const r = buildInvoice(base([line('A', 300000, 50000)]))
    expect(r.payload.itemInfo).toHaveLength(2)
    expect(r.payload.itemInfo[1]?.itemName).toBe('Phí phụ trội thời gian sử dụng xe điện')
    expect(r.total).toBe(350000)
  })
  it('dòng bù giờ ghi số phút giống hóa đơn kế toán', () => {
    const l = { ...line('A', 300000, 120000), overtimeMin: 15 }
    const r = buildInvoice(base([l]))
    expect(r.payload.itemInfo[1]?.itemName).toBe('Phí phụ trội thời gian sử dụng xe điện (15 phút)')
  })
  it('thanh toán: luôn ghi TM/CK dù tiền mặt hay chuyển khoản', () => {
    for (const m of ['Tiền mặt (lái xe thu)', 'Chuyển khoản', 'Tiền mặt']) {
      expect(buildInvoice(base([line('A', 1000, 0, m)])).payload.payments[0]?.paymentMethodName).toBe('TM/CK')
    }
  })
  it('không bao giờ có SĐT người mua và không gửi ngày lập', () => {
    const s = JSON.stringify(buildInvoice(base([line('A', 300000)])).payload)
    expect(s).not.toContain('buyerPhoneNumber')
    expect(s).not.toContain('invoiceIssuedDate')
  })
  it('thuế 0% → không có tiền thuế', () => {
    const r = buildInvoice(base([line('A', 300000)], 0))
    expect(r.tax).toBe(0)
    expect(r.before).toBe(300000)
  })
})

describe('thuế 10% từ 2027', () => {
  it('giá vé giữ nguyên, tách thuế 10%, tổng đúng tiền đã thu', () => {
    expect(splitGross(400_000, 10)).toEqual({ net: 363_636, tax: 36_364 })
    for (const g of [200_000, 250_000, 400_000, 600_000, 800_000, 67_000]) {
      const r = splitGross(g, 10)
      expect(r.net + r.tax).toBe(g)
    }
  })
})
