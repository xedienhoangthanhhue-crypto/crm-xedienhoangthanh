import { describe, expect, it } from 'vitest'
import {
  countdownText,
  type DriverRow,
  isLate,
  lateMinutes,
  type MyOrder,
  overtimeFee,
  photoPath,
  photoStamp,
  queueOf,
  queueSpot,
  scaleToFit,
  secondsLeft,
  WAIT_ALERT_MIN,
  waitedMinutes,
} from './driver'

const row = (
  code: string,
  state: DriverRow['state'],
  queuedAt: string | null,
  extra: Partial<DriverRow> = {},
): DriverRow => ({
  staffCode: code,
  fullName: code,
  team: '',
  carCode: '01',
  state,
  queuedAt,
  assignedAt: null,
  orderCode: null,
  trips: 0,
  notice: '',
  ...extra,
})

describe('hàng lượt', () => {
  const rows = [
    row('C', 'cho', '2026-12-03T03:03:00Z'),
    row('A', 'cho', '2026-12-03T03:01:00Z'),
    row('X', 'dang_chay', '2026-12-03T03:00:00Z'),
    row('B', 'cho', '2026-12-03T03:02:00Z'),
  ]
  it('chỉ lấy người đang chờ, theo giờ xếp hàng', () => {
    expect(queueOf(rows).map((r) => r.staffCode)).toEqual(['A', 'B', 'C'])
  })
  it('vị trí + người trên/dưới', () => {
    const s = queueSpot(queueOf(rows), 'B')
    expect(s?.position).toBe(2)
    expect(s?.ahead?.staffCode).toBe('A')
    expect(s?.behind?.staffCode).toBe('C')
    expect(queueSpot(queueOf(rows), 'A')?.ahead).toBeNull()
    expect(queueSpot(queueOf(rows), 'X')).toBeNull()
  })
})

describe('tới lượt quá 3 phút', () => {
  const now = Date.parse('2026-12-03T03:10:00Z')
  it('đủ 3 phút → tô vàng', () => {
    expect(isLate(row('A', 'toi_luot', null, { assignedAt: '2026-12-03T03:07:00Z' }), now)).toBe(true)
    expect(isLate(row('A', 'toi_luot', null, { assignedAt: '2026-12-03T03:08:30Z' }), now)).toBe(false)
    expect(isLate(row('A', 'cho', null, { assignedAt: '2026-12-03T03:00:00Z' }), now)).toBe(false)
  })
})

describe('đếm ngược gói', () => {
  const order: MyOrder = {
    code: 'HD-1',
    status: 'Đang chạy',
    guests: 3,
    vehicles: 1,
    pickup: '',
    routeName: 'T02',
    startedAt: '2026-12-03T03:00:00Z',
    durationMin: 60,
    photos: '',
  }
  it('còn / quá phút', () => {
    const text = (iso: string) => countdownText(secondsLeft(order, Date.parse(iso)) ?? Number.NaN)
    expect(text('2026-12-03T03:00:00Z')).toBe('Còn 60:00')
    expect(text('2026-12-03T03:00:15Z')).toBe('Còn 59:45')
    expect(text('2026-12-03T03:59:55Z')).toBe('Còn 0:05')
    expect(text('2026-12-03T04:10:07Z')).toBe('Quá 10:07')
  })
  it('phút trễ tính tiền: 5 phút 1 giây là 6 phút', () => {
    expect([12, 0, -1, -300, -301, -600].map(lateMinutes)).toEqual([0, 0, 1, 5, 6, 10])
  })
  it('gói không có thời lượng → không đếm', () => {
    expect(secondsLeft({ ...order, durationMin: null }, Date.now())).toBeNull()
  })
})

describe('ảnh trả khách', () => {
  const t = new Date('2026-12-03T03:04:05Z') // 10:04:05 giờ VN
  it('đường dẫn có mã đơn + mã lái xe + giờ VN, đúng mẫu máy chủ cho phép', () => {
    const p = photoPath('HD-261203-0001', 'NS-14', t)
    expect(p).toBe('2026-12-03/HD-261203-0001_NS-14_100405.jpg')
    expect(p).toMatch(/^[A-Za-z0-9._/-]{5,200}$/)
    expect(p).toContain('_NS-14_')
  })
  it('dấu chữ trên ảnh', () => {
    expect(photoStamp('HD-1', 'NS-14', '07', t)).toBe('HD-1 · NS-14 · xe 07 · 03/12/2026 10:04:05')
  })
  it('nén về cạnh dài 1280', () => {
    expect(scaleToFit(1920, 1080)).toEqual({ width: 1280, height: 720 })
    expect(scaleToFit(800, 600)).toEqual({ width: 800, height: 600 })
  })
})

describe('khách chờ xe (10/12/2026)', () => {
  it('tính số phút đã chờ theo giờ máy chủ, không âm', () => {
    const t = '2026-12-10T02:00:00Z'
    expect(waitedMinutes(t, Date.parse('2026-12-10T02:09:59Z'))).toBe(9)
    expect(waitedMinutes(t, Date.parse('2026-12-10T02:10:00Z'))).toBe(WAIT_ALERT_MIN)
    expect(waitedMinutes(t, Date.parse('2026-12-10T01:59:00Z'))).toBe(0)
  })
})

describe('overtimeFee', () => {
  const rates = [
    { fromMin: 6, amount: 30000 },
    { fromMin: 10, amount: 60000 },
    { fromMin: 15, amount: 90000 },
  ]
  it('trễ tới 5 phút không thu', () => {
    expect(overtimeFee(0, rates, 1)).toBe(0)
    expect(overtimeFee(5, rates, 1)).toBe(0)
  })
  it('lấy mức cao nhất đã tới, không phụ thuộc thứ tự bảng', () => {
    expect(overtimeFee(6, rates, 1)).toBe(30000)
    expect(overtimeFee(12, [...rates].reverse(), 1)).toBe(60000)
    expect(overtimeFee(200, rates, 1)).toBe(90000)
  })
  it('tính theo số xe', () => expect(overtimeFee(12, rates, 2)).toBe(120000))
  it('chưa tải được bảng giá thì không bịa số', () => expect(overtimeFee(12, [], 1)).toBeNull())
})
