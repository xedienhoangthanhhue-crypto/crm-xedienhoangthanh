import { describe, expect, it } from 'vitest'
import { COMPANY, type ReceiptOrder, receiptView, vietQrUrl, vndInWords } from './receipt'
import {
  carsFor,
  clampGuests,
  cleanTax,
  displayTotal,
  isValidTax,
  minutesLeft,
  overtimeLevel,
  shortRouteName,
} from './sale'

describe('số xe và tiền hiển thị', () => {
  it('ceil(khách / 7)', () => {
    expect([1, 7, 8, 14, 15, 99].map(carsFor)).toEqual([1, 1, 2, 2, 3, 15])
  })
  it('kẹp số khách 1–99, giá trị rác về 1', () => {
    expect(clampGuests(0)).toBe(1)
    expect(clampGuests(500)).toBe(99)
    expect(clampGuests(Number.NaN)).toBe(1)
    expect(clampGuests(3.9)).toBe(3)
  })
  it('giá × số xe', () => {
    expect(displayTotal(400000, 15)).toBe(1200000)
  })
  it('tên gói rút gọn giống legacy', () => {
    expect(shortRouteName('Gói 60 phút (Chủ lực)')).toBe('Gói 60 phút')
  })
  it('mã số thuế cần ≥ 10 chữ số', () => {
    expect(cleanTax('0123 456-789a')).toBe('0123456-789')
    expect(isValidTax('0123456789')).toBe(true)
    expect(isValidTax('12345')).toBe(false)
    expect(isValidTax('0123456789-001')).toBe(true)
    expect(isValidTax('01234567890')).toBe(false)
    expect(isValidTax('ABC1234567')).toBe(false)
  })
  it('phút còn lại / quá giờ', () => {
    const now = new Date('2026-01-01T10:00:00Z').getTime()
    expect(minutesLeft('2026-01-01T09:30:00Z', 60, now)).toBe(30)
    expect(minutesLeft('2026-01-01T08:30:00Z', 60, now)).toBe(-30)
    expect(minutesLeft(null, 60, now)).toBeNull()
    expect(minutesLeft('2026-01-01T09:30:00Z', null, now)).toBeNull()
  })
})

describe('đọc tiền bằng chữ', () => {
  it.each([
    [0, 'Không đồng'],
    [250000, 'Hai trăm năm mươi nghìn đồng'],
    [1200000, 'Một triệu hai trăm nghìn đồng'],
    [105000, 'Một trăm linh năm nghìn đồng'],
    [21000, 'Hai mươi mốt nghìn đồng'],
    [-250000, 'Âm hai trăm năm mươi nghìn đồng'],
  ])('%i → %s', (n, s) => {
    expect(vndInWords(n)).toBe(s)
  })
})

const order: ReceiptOrder = {
  code: 'HD-261202-0001',
  createdAt: '2026-12-02T03:00:00Z',
  endedAt: null,
  routeName: 'Gói 60 phút',
  customerName: 'Khách lẻ',
  phone: '',
  guests: 2,
  vehicles: 1,
  vehicleCodes: '07',
  amount: 400000,
  overtimeMin: 0,
  overtimeAmount: 0,
  paymentMethod: 'Chuyển khoản QR',
  paid: true,
  driverCodes: '',
  cashier: 'Quầy',
  invoice: null,
}
const bank = { bankCode: 'VCB', bankAcc: '123456789', bankName: 'CTY HOANG THANH' }

describe('vé / phiếu thu', () => {
  it('số vé và tiêu đề', () => {
    const v = receiptView(order, 've', bank)
    expect(v.no).toBe('HD-261202-0001')
    expect(v.title).toBe('VÉ XE ĐIỆN')
    expect(v.total).toBe(400000)
  })
  it('vé chuyển khoản ĐÃ thu: không QR, không cảnh báo chưa cài tài khoản (lỗi legacy #17)', () => {
    const v = receiptView(order, 've', null)
    expect(v.qr).toBe('')
    expect(v.needBankSetup).toBe(false)
  })
  it('phiếu bù giờ: thu thêm đúng số bù giờ máy chủ chốt, QR nội dung <mã> tien bu gio', () => {
    const v = receiptView({ ...order, amount: 450000, overtimeAmount: 50000, overtimeMin: 7 }, 'bugio', bank)
    expect(v.no).toBe('HD-261202-0001')
    expect(v.total).toBe(50000)
    expect(v.base).toBe(400000)
    expect(v.qr).toContain('addInfo=HD-261202-0001+tien+bu+gio')
    expect(v.qr).toContain('amount=50000')
  })
  it('vé bù giờ ĐÃ thu: theo cách trả và hóa đơn của khoản bù giờ, không QR (0124)', () => {
    const invoice = { template: '5', series: 'C26GPA', no: '40002', lookupCode: 'BG', vat: 8 }
    const slip = {
      label: 'Phí phụ trội thời gian sử dụng xe điện (10 phút)',
      billedMin: 10,
      method: 'Chuyển khoản QR',
      receivedAt: '2026-12-25T07:00:00Z',
      cashier: 'Quầy B',
      invoice,
    }
    const ticketInvoice = { ...invoice, no: '40001' }
    const o = { ...order, amount: 460000, overtimeAmount: 60000, overtimeMin: 12, slip, ticketInvoice }
    const v = receiptView(o, 'bugio', bank)
    expect(v.title).toBe('VÉ BÙ GIỜ')
    expect(v.unit).toBe(60000)
    expect(v.qr).toBe('')
    expect(v.when).toBe(slip.receivedAt)
    expect(v.invoiceNo?.no).toBe('40002')
    expect(receiptView(o, 've', bank).invoiceNo?.no).toBe('40001')
    expect(receiptView(o, 've', bank).total).toBe(400000)
  })
  it('bù giờ chuyển khoản mà chưa có tài khoản → cảnh báo', () => {
    expect(
      receiptView({ ...order, amount: 450000, overtimeAmount: 50000 }, 'bugio', null).needBankSetup,
    ).toBe(true)
  })
  it('VietQR rỗng khi chưa cài tài khoản', () => {
    expect(vietQrUrl(null, 1, 'x')).toBe('')
    expect(vietQrUrl(bank, 1000, 'HD-1')).toContain('VCB-123456789')
  })
  it('thông tin công ty giữ nguyên legacy', () => {
    expect(COMPANY.mst).toBe('3301463399')
  })
})

describe('ô bù giờ', () => {
  it('xếp số phút trễ vào đúng mức, tới 5 phút thì không có mức', () => {
    const rates = [6, 10, 15, 20, 25, 30].map((fromMin) => ({ fromMin }))
    expect([0, 5, 6, 9, 10, 14, 16, 24, 25, 29, 30, 130].map((m) => overtimeLevel(rates, m))).toEqual([
      null,
      null,
      6,
      6,
      10,
      10,
      15,
      20,
      25,
      25,
      30,
      30,
    ])
  })
})

describe('nhập số xe', () => {
  it('số xe nằm trong 1..14, số khách của đơn = số xe × 7 vẫn ra đúng số xe', async () => {
    const { clampCars, SEATS_PER_CAR, MAX_CARS } = await import('./sale')
    expect(clampCars(0)).toBe(1)
    expect(clampCars(99)).toBe(MAX_CARS)
    expect(MAX_CARS * SEATS_PER_CAR).toBeLessThanOrEqual(99)
    for (const n of [1, 2, 3, 14]) expect(carsFor(n * SEATS_PER_CAR)).toBe(n)
  })
})
