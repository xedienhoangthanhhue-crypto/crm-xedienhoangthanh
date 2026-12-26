import { describe, expect, it } from 'vitest'
import { whereSince } from '@/shared/lib/car-where'
import type { GpsCar } from './fleet'
import { arrivedCars, carWhere, distanceText } from './places'

const NOW = Date.parse('2026-12-26T09:00:00Z')
const MIN = 60_000
const xe = (over: Partial<GpsCar> = {}): GpsCar => ({
  code: '20',
  plate: '',
  lat: 16.468472,
  lng: 107.577792,
  speed: 0,
  status: '',
  statusSec: 0,
  dayKm: 0,
  at: NOW - 10_000,
  ...over,
})

const gpsWhere = (g: GpsCar, since: number, now: number) => whereSince(carWhere(g, now), since, now)

describe('GPS: xe đã về bãi chưa', () => {
  it('đứng ở bãi Thái Hòa sau khi trả khách → đã về bãi', () => {
    const w = gpsWhere(xe(), NOW - 20 * MIN, NOW)
    expect(w?.kind).toBe('home')
    expect(w?.text).toBe('Đã về bãi Thái Hòa')
  })
  it('đỗ dọc đường đất vào bãi vẫn là ở bãi; đứng ở điểm trả khách Kiến Trung, Chương Đức thì chưa về', () => {
    const at = (lat: number, lng: number) => gpsWhere(xe({ lat, lng }), NOW - 5 * MIN, NOW)?.kind
    expect(at(16.4681, 107.57701)).toBe('home')
    expect(at(16.47108, 107.57653)).toBe('away')
    expect(at(16.46802, 107.575)).toBe('away')
  })
  it('đỗ ở bãi, tắt máy nên tín hiệu thưa → vẫn tính đã về', () =>
    expect(gpsWhere(xe({ at: NOW - 15 * MIN }), NOW - 20 * MIN, NOW)?.kind).toBe('home'))
  it('tín hiệu có TRƯỚC lúc trả khách → chưa biết, không báo đã về', () =>
    expect(gpsWhere(xe({ at: NOW - 25 * MIN }), NOW - 20 * MIN, NOW)).toMatchObject({
      kind: 'lost',
      text: 'GPS mất tín hiệu 25 phút',
    }))
  it('chạy ngang qua bãi thì chưa phải đã về', () =>
    expect(gpsWhere(xe({ speed: 18 }), NOW - 5 * MIN, NOW)?.kind).toBe('away'))
  it('đứng ở bãi khác → nói rõ bãi nào', () => {
    const w = gpsWhere(xe({ lat: 16.471338, lng: 107.581577 }), NOW - 5 * MIN, NOW)
    expect(w?.kind).toBe('place')
    expect(w?.text).toMatch(/^Đang ở bãi Dịch vụ \(cách Thái Hòa 5\d0\u00a0m\)$/)
  })
  it('đang trên đường: khoảng cách + tốc độ', () => {
    const w = gpsWhere(xe({ lat: 16.4783, speed: 14.4 }), NOW - 5 * MIN, NOW)
    expect(w?.kind).toBe('away')
    expect(w?.text).toBe('Còn cách bãi 1,1\u00a0km · đang chạy 14\u00a0km/h')
  })
  it('ngoài đường mà mất tín hiệu quá 5 phút → báo mất tín hiệu', () =>
    expect(gpsWhere(xe({ lat: 16.4783, at: NOW - 8 * MIN }), NOW - 20 * MIN, NOW)?.kind).toBe('lost'))
  it('xe không có GPS → null để dùng giờ dự kiến', () => expect(whereSince(undefined, null, NOW)).toBeNull())
  it('chuẩn hoá số xe và không để lộ toạ độ', () => {
    const w = carWhere(xe({ code: ' 20 ' }), NOW)
    expect(w.code).toBe('20')
    expect(Object.keys(w).sort()).toEqual(['at', 'code', 'kind', 'meters', 'text'])
  })
  it('khoảng cách dễ đọc', () => {
    expect(distanceText(3)).toBe('10\u00a0m')
    expect(distanceText(846)).toBe('850\u00a0m')
    expect(distanceText(1240)).toBe('1,2\u00a0km')
  })
})

describe('GPS tự ghi xe đã về bãi', () => {
  const home = (code: string, at: number) => carWhere(xe({ code, at }), NOW)
  const since = (code: string, min: number) => ({ code, sinceMs: NOW - min * MIN })
  it('chỉ lấy xe đang về mà GPS thấy ở bãi sau lúc trả khách ít nhất 1 phút', () => {
    const cars = [
      home('20', NOW - MIN),
      home('35', NOW - 15 * MIN), // tín hiệu có trước lúc trả khách
      home('53', NOW), // vừa trả khách chưa đầy 1 phút
      home('72', NOW), // không phải xe đang về
      carWhere(xe({ code: '78', lat: 16.4783 }), NOW), // còn ngoài đường
    ]
    const back = [since('20', 10), since('35', 10), since('53', 0.5), since('78', 10)]
    expect(arrivedCars(back, cars)).toEqual([{ code: '20', at: NOW - MIN }])
  })
})
