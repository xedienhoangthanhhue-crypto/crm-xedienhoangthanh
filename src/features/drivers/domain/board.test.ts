import { describe, expect, it } from 'vitest'
import { expectedBackMs, progress, type RunningTrip, tripMinutes } from './board'

const NOW = Date.parse('2026-12-14T03:00:00Z')
const trip = (over: Partial<RunningTrip> = {}): RunningTrip => ({
  staffCode: 'A',
  fullName: 'A',
  team: '',
  carCode: '01',
  routeName: 'T',
  durationMin: 60,
  guests: 2,
  startedAt: '2026-12-14T02:40:00Z',
  dropoffPlace: null,
  returnMin: null,
  viaGallery: false,
  ...over,
})

describe('giám sát chéo lái xe', () => {
  it('đã chạy 20, còn 40', () => expect(progress(trip(), NOW)).toEqual({ ran: 20, left: 40, leftSec: 2400 }))
  it('quá giờ → âm', () => expect(progress(trip({ startedAt: '2026-12-14T01:40:00Z' }), NOW).left).toBe(-20))
  it('chưa biết điểm trả → chưa có giờ về', () => expect(expectedBackMs(trip(), NOW)).toBeNull())
  it('giờ về = hết gói + đường về', () =>
    expect(expectedBackMs(trip({ returnMin: 10 }), NOW)).toBe(NOW + 50 * 60000))
  it('đã quá gói → chỉ tính đường về', () =>
    expect(expectedBackMs(trip({ returnMin: 5, startedAt: '2026-12-14T01:40:00Z' }), NOW)).toBe(
      NOW + 5 * 60000,
    ))
  it('thời gian một chuyến', () =>
    expect(tripMinutes({ startedAt: '2026-12-14T01:00:00Z', dropoffAt: '2026-12-14T01:55:00Z' })).toBe(55))
})
