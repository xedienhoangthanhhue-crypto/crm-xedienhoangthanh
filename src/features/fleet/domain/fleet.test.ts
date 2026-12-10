import { describe, expect, it } from 'vitest'
import {
  agoText,
  cleanVehicleCode,
  type FleetCar,
  fleetCsv,
  gpsLost,
  isValidVehicleCode,
  mapTone,
  metersBetween,
  parkedAt,
  parseBulk,
  tripMinutesLeft,
} from './fleet'

describe('xe ở bãi (bản đồ)', () => {
  const places = [
    { name: 'Thái Hòa', lat: 16.4693, lng: 107.5777 },
    { name: 'Dịch vụ', lat: 16.471338, lng: 107.581577 },
  ]
  it('đo khoảng cách đúng cỡ', () => {
    // 0,001 độ vĩ ≈ 111 m
    expect(Math.round(metersBetween({ lat: 16, lng: 107 }, { lat: 16.001, lng: 107 }))).toBe(111)
  })
  it('xe đứng gần bãi nào thì vào bãi đó', () => {
    expect(parkedAt({ lat: 16.46845, lng: 107.57775, speed: 0 }, places)?.name).toBe('Thái Hòa')
    expect(parkedAt({ lat: 16.471525, lng: 107.582378, speed: 0 }, places)?.name).toBe('Dịch vụ')
  })
  it('xe đang chạy hoặc ở xa bãi thì không gom', () => {
    expect(parkedAt({ lat: 16.46845, lng: 107.57775, speed: 20 }, places)).toBeNull()
    expect(parkedAt({ lat: 16.48, lng: 107.59, speed: 0 }, places)).toBeNull()
  })
})

const car = (over: Partial<FleetCar> = {}): FleetCar => ({
  code: '71',
  plate: '75HC 00071',
  seats: 7,
  status: 'Sẵn sàng',
  battery: 90,
  location: '',
  nextMaint: '',
  note: '',
  driver: '',
  tripsToday: 0,
  trip: null,
  ...over,
})
const NOW = Date.parse('2026-12-05T03:00:00Z')

describe('mã xe', () => {
  it('bỏ khoảng trắng, in hoa', () => expect(cleanVehicleCode(' ht 01 ')).toBe('HT01'))
  it('chỉ chữ số . _ -', () => {
    expect(isValidVehicleCode('HT-01')).toBe(true)
    expect(isValidVehicleCode('a b!')).toBe(false)
    expect(isValidVehicleCode('')).toBe(false)
  })
})

describe('nhập nhiều xe', () => {
  it('đọc mã, biển số, số chỗ; bỏ dòng trống / mã sai / trùng', () => {
    const r = parseBulk('71, 75HC 00071, 7\n\n72;75HC 00072;16\n71\nbad code!\n73')
    expect(r.rows).toEqual([
      { code: '71', plate: '75HC 00071', seats: 7 },
      { code: '72', plate: '75HC 00072', seats: 16 },
      { code: '73', plate: '', seats: 7 },
    ])
    expect(r.invalid).toBe(1)
  })
})

describe('màu ghim bản đồ', () => {
  const trip = (startMin: number, duration: number | null) => ({
    code: 'HD-1',
    routeName: 'T02',
    guests: 3,
    startedAt: new Date(NOW - startMin * 60000).toISOString(),
    durationMin: duration,
  })
  it('theo trạng thái và thời gian còn lại', () => {
    expect(mapTone(undefined, NOW)).toBe('other')
    expect(mapTone(car(), NOW)).toBe('ready')
    expect(mapTone(car({ status: 'Bảo trì' }), NOW)).toBe('other')
    expect(mapTone(car({ status: 'Đang chạy', trip: trip(10, 60) }), NOW)).toBe('running')
    expect(mapTone(car({ status: 'Đang chạy', trip: trip(55, 60) }), NOW)).toBe('soon')
    expect(mapTone(car({ status: 'Đang chạy', trip: trip(70, 60) }), NOW)).toBe('over')
    expect(mapTone(car({ status: 'Đang chạy', trip: trip(70, null) }), NOW)).toBe('running')
  })
  it('số phút còn lại', () => expect(tripMinutesLeft(trip(20, 60), NOW)).toBe(40))
})

describe('CSV', () => {
  it('có BOM, tiêu đề không dấu, bọc dấu nháy', () => {
    const csv = fleetCsv([car({ note: 'xe "mới"' })])
    expect(csv.startsWith('﻿"So hieu"')).toBe(true)
    expect(csv).toContain('"xe ""mới"""')
  })
})

describe('GPS', () => {
  it('mất kết nối khi cũ quá 2 phút hoặc stale', () => {
    expect(gpsLost(NOW - 30_000, NOW, false)).toBe(false)
    expect(gpsLost(NOW - 150_000, NOW, false)).toBe(true)
    expect(gpsLost(NOW, NOW, true)).toBe(true)
  })
  it('"x phút trước"', () => {
    expect(agoText(NOW - 20_000, NOW)).toBe('20 giây trước')
    expect(agoText(NOW - 120_000, NOW)).toBe('2 phút trước')
  })
})

describe('CSV đội xe chống công thức Excel', () => {
  it('đặt dấu nháy trước ô bắt đầu bằng = nhưng không đụng số', async () => {
    const { fleetCsv } = await import('./fleet')
    const car = {
      code: '01',
      plate: '=HYPERLINK("x")',
      seats: 7,
      driver: '',
      status: 'Sẵn sàng',
      note: '',
      battery: null,
      nextMaint: '',
    } as never
    const csv = fleetCsv([car])
    expect(csv).toContain(`"'=HYPERLINK(""x"")"`)
    expect(csv).toContain('"7"')
  })
})
