import { describe, expect, it } from 'vitest'
import {
  countdownText,
  type DriverRow,
  isLate,
  type MyOrder,
  minutesLeft,
  missingChecks,
  photoPath,
  photoStamp,
  queueOf,
  queueSpot,
  scaleToFit,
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
    expect(minutesLeft(order, Date.parse('2026-12-03T03:20:00Z'))).toBe(40)
    expect(countdownText(40)).toBe('Còn 40 phút')
    expect(countdownText(minutesLeft(order, Date.parse('2026-12-03T04:10:00Z')))).toBe('Quá 10 phút')
  })
  it('gói không có thời lượng → không đếm', () => {
    expect(minutesLeft({ ...order, durationMin: null }, Date.now())).toBeNull()
    expect(countdownText(null)).toBe('')
  })
})

describe('kiểm xe', () => {
  it('liệt kê mục chưa tick', () => {
    expect(missingChecks({ tires: true, lights: false, brakes: true, mirrors: false, seats: true })).toEqual([
      'Đèn - xi nhan - còi',
      'Gương',
    ])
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
