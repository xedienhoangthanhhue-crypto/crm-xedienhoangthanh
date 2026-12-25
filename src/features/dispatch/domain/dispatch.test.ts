import { describe, expect, it } from 'vitest'
import {
  type ActiveOrder,
  carList,
  hhmmVn,
  isWaiveOutlier,
  minutesSince,
  type OvertimeRow,
  overtimeTotals,
  publicOvertime,
  queueEtas,
  returnEta,
  returningMinutes,
  type TripFeedRow,
  tripLeft,
  tripOutcome,
  type WaitingOrder,
  type WaiveStat,
} from './dispatch'

const NOW = Date.parse('2026-12-04T02:00:00Z') // 09:00 giờ Việt Nam

const waiting = (code: string, vehicles = 1): WaitingOrder => ({
  code,
  customer: '',
  phone: '',
  guests: 3,
  vehicles,
  routeCode: 'T02',
  routeName: '',
  pickup: '',
  source: '',
  createdAt: '2026-12-04T01:50:00Z',
  inQueue: false,
  drivers: '',
  cars: '',
  groupSeq: null,
  groupSize: null,
})
const active = (over: Partial<ActiveOrder>): ActiveOrder => ({
  code: 'A',
  customer: '',
  guests: 3,
  vehicles: 1,
  routeCode: 'T02',
  routeName: '',
  durationMin: 60,
  cars: '01',
  startedAt: '2026-12-04T01:30:00Z',
  drivers: '',
  hasPhoto: false,
  groupSeq: null,
  groupSize: null,
  ...over,
})

describe('thời gian', () => {
  it('đếm phút chờ', () => expect(minutesSince('2026-12-04T01:50:00Z', NOW)).toBe(10))
  it('không có mốc → 0', () => expect(minutesSince(null, NOW)).toBe(0))
  it('giờ Việt Nam', () => expect(hhmmVn(NOW)).toBe('09:00'))
})

describe('tripLeft', () => {
  it('gói 60 phút đã đi 30 → còn 30', () =>
    expect(tripLeft(active({}), NOW)).toEqual({ left: 30, exact: true }))
  it('quá giờ → âm', () =>
    expect(tripLeft(active({ startedAt: '2026-12-04T00:30:00Z' }), NOW)?.left).toBe(-30))
  it('gói không tính giờ dùng ước tính', () =>
    expect(
      tripLeft(active({ durationMin: null, routeCode: 'T06', startedAt: '2026-12-04T01:50:00Z' }), NOW),
    ).toEqual({
      left: 10,
      exact: false,
    }))
  it('không ước tính được → null', () =>
    expect(tripLeft(active({ durationMin: null, routeCode: 'T99' }), NOW)).toBeNull())
})

describe('queueEtas', () => {
  it('có xe sẵn sàng → có ngay', () => {
    const r = queueEtas([waiting('W1')], 1, [], NOW)
    expect(r.W1?.at).toBe(NOW)
  })
  it('hết xe → chờ xe đang chạy về sớm nhất', () => {
    const r = queueEtas([waiting('W1')], 0, [active({ cars: '07' })], NOW)
    expect(r.W1?.cars).toEqual(['07'])
    expect(r.W1?.at).toBe(Date.parse('2026-12-04T02:30:00Z'))
    expect(r.W1?.est).toBe(false)
  })
  it('không đủ xe cho đoàn → null', () => {
    expect(queueEtas([waiting('W1', 2)], 1, [], NOW).W1).toBeNull()
  })
  it('đoàn sau lấy xe sau đoàn trước', () => {
    const r = queueEtas([waiting('W1'), waiting('W2')], 1, [active({ cars: '07' })], NOW)
    expect(r.W1?.at).toBe(NOW)
    expect(r.W2?.cars).toEqual(['07'])
  })
  it('gói ước tính được đánh dấu est', () => {
    const r = queueEtas(
      [waiting('W1')],
      0,
      [active({ routeCode: 'T07', durationMin: null, cars: '03' })],
      NOW,
    )
    expect(r.W1?.est).toBe(true)
  })
})

describe('returningMinutes', () => {
  it('vừa trả 5 phút trước', () => expect(returningMinutes('Đang về bãi · trả khách 08:55', NOW)).toBe(5))
  it('qua nửa đêm vẫn tính', () =>
    expect(returningMinutes('Đang về bãi · trả khách 23:55', Date.parse('2026-12-10T17:05:00Z'))).toBe(10))
  it('XE VỀ ở quầy cũng tính', () => expect(returningMinutes('Đang về bãi · xe về 08:50', NOW)).toBe(10))
  it('quá 30 phút → bỏ nhãn', () => expect(returningMinutes('Đang về bãi · trả khách 08:00', NOW)).toBeNull())
  it('vị trí khác → null', () => expect(returningMinutes('Sau Điện Thái Hòa', NOW)).toBeNull())
})

describe('carList', () => {
  it('tách mã xe', () => expect(carList('01, 02 ,')).toEqual(['01', '02']))
})

describe('overtimeTotals', () => {
  const row = (charged: number, max: number): OvertimeRow => ({
    code: 'X',
    routeName: '',
    cars: '',
    drivers: '',
    guests: 1,
    vehicles: 1,
    counter: '',
    endedAt: null,
    overtimeMin: 10,
    charged,
    max,
    by: '',
    reason: '',
    reconciled: false,
  })
  it('cộng đã thu, trần và đếm đơn giảm/miễn', () =>
    expect(overtimeTotals([row(100000, 100000), row(0, 50000), row(20000, 30000)])).toEqual({
      charged: 120000,
      max: 180000,
      reduced: 2,
    }))
  it('rỗng → 0', () => expect(overtimeTotals([])).toEqual({ charged: 0, max: 0, reduced: 0 }))
})

describe('tripOutcome', () => {
  const row = (over: Partial<TripFeedRow>): TripFeedRow => ({
    code: 'X',
    routeName: '',
    planned: 60,
    cars: '03',
    drivers: '',
    guests: 2,
    vehicles: 1,
    status: 'Hoàn tất',
    startedAt: '2026-12-04T02:00:00Z',
    dropoffAt: null,
    endedAt: null,
    overtimeMin: 0,
    charged: 0,
    max: 0,
    by: '',
    reason: '',
    waiveStatus: null,
    waiveAmount: 0,
    waiveBy: '',
    waiveDecidedBy: '',
    pickupPhotoAt: null,
    pickupRequired: false,
    pickupSkipReason: '',
    pickupScannedAt: null,
    pickupViaGallery: false,
    dropoffPlace: '',
    ...over,
  })
  it('đúng giờ', () => expect(tripOutcome(row({}), NOW).tone).toBe('ok'))
  it('quá nhưng trong ngưỡng miễn', () =>
    expect(tripOutcome(row({ overtimeMin: 8, max: 0 }), NOW).tone).toBe('grace'))
  it('thu đủ', () =>
    expect(tripOutcome(row({ overtimeMin: 25, max: 125000, charged: 125000 }), NOW).tone).toBe('paid'))
  it('bị miễn nêu rõ số tiền', () => {
    const o = tripOutcome(row({ overtimeMin: 25, max: 125000, charged: 0 }), NOW)
    expect(o.tone).toBe('waived')
    expect(o.text).toContain('MIỄN')
  })
  it('chờ duyệt miễn: nêu rõ vẫn tạm thu đủ', () => {
    const o = tripOutcome(
      row({ overtimeMin: 60, max: 300000, charged: 300000, waiveStatus: 'cho_duyet', waiveAmount: 300000 }),
      NOW,
    )
    expect(o.tone).toBe('pending')
    expect(o.text).toContain('CHỜ DUYỆT')
  })
  it('bị từ chối miễn', () =>
    expect(
      tripOutcome(
        row({ overtimeMin: 60, max: 300000, charged: 300000, waiveStatus: 'tu_choi', waiveAmount: 300000 }),
        NOW,
      ).tone,
    ).toBe('rejected'))
  it('đã duyệt miễn hiện như bị miễn', () =>
    expect(
      tripOutcome(
        row({ overtimeMin: 60, max: 300000, charged: 0, waiveStatus: 'da_duyet', waiveAmount: 300000 }),
        NOW,
      ).tone,
    ).toBe('waived'))
  it('đang chạy quá giờ', () => {
    const o = tripOutcome(row({ status: 'Đang chạy', startedAt: '2026-12-04T00:30:00Z' }), NOW)
    expect(o.tone).toBe('run')
    expect(o.text).toContain('quá 30')
  })
})

describe('isWaiveOutlier', () => {
  const st = (waived: number, over: number): WaiveStat => ({
    code: 'A',
    name: 'A',
    trips: 20,
    over,
    waived,
    waivedAmount: 0,
    charged: 0,
  })
  it('miễn ít → bình thường', () => expect(isWaiveOutlier(st(2, 2))).toBe(false))
  it('miễn nhiều và chiếm tỷ lệ cao → cảnh báo', () => expect(isWaiveOutlier(st(4, 8))).toBe(true))
  it('miễn nhiều nhưng tỷ lệ thấp → không', () => expect(isWaiveOutlier(st(3, 20))).toBe(false))
})

describe('returnEta', () => {
  it('còn 15 phút', () =>
    expect(returnEta('Đang về bãi · trả khách 08:55 · về bãi 09:15', NOW)).toEqual({ at: '09:15', left: 15 }))
  it('quá giờ hẹn → 0', () =>
    expect(returnEta('Đang về bãi · trả khách 08:40 · về bãi 08:50', NOW)?.left).toBe(0))
  it('không có điểm trả → null', () => expect(returnEta('Đang về bãi · trả khách 08:55', NOW)).toBeNull())
})

describe('khung quá giờ khách thấy khi quét vé', () => {
  const t = {
    status: 'Hoàn tất',
    overtimeMin: 12,
    overtimeCharged: 60000,
    overtimeMax: 60000,
    overtimePaid: false,
    liveOvertimeMin: 0,
    liveOvertimeEst: 0,
    waiveStatus: null,
    levelFrom: 10,
    levelTo: 14,
  } as const
  it('trễ 12 phút chưa thu: đúng tiền và mức', () => {
    expect(publicOvertime(t)).toEqual({
      minutes: 12,
      live: false,
      amount: 60000,
      level: '10–14 phút',
      state: 'can_tra',
    })
  })
  it('đã thu, được miễn, đang xét', () => {
    expect(publicOvertime({ ...t, overtimePaid: true })?.state).toBe('da_thu')
    expect(publicOvertime({ ...t, overtimeCharged: 0, waiveStatus: 'da_duyet' })?.state).toBe('duoc_mien')
    expect(publicOvertime({ ...t, waiveStatus: 'cho_duyet' })?.state).toBe('dang_xet')
    // điều hành miễn ngay lúc trả khách: không có trạng thái duyệt
    expect(publicOvertime({ ...t, overtimeCharged: 0 })?.state).toBe('duoc_mien')
  })
  it('đang chạy: tạm tính; từ 30 phút không có mức trên', () => {
    const live = {
      ...t,
      status: 'Đang chạy',
      liveOvertimeMin: 34,
      liveOvertimeEst: 250000,
      levelFrom: 30,
      levelTo: null,
    }
    expect(publicOvertime(live)).toMatchObject({
      minutes: 34,
      live: true,
      amount: 250000,
      level: 'từ 30 phút',
      state: 'tam_tinh',
    })
  })
  it('trễ 4 phút không thu; đúng giờ / đã hủy thì không có khung', () => {
    expect(
      publicOvertime({
        ...t,
        overtimeMin: 4,
        overtimeCharged: 0,
        overtimeMax: 0,
        levelFrom: null,
        levelTo: null,
      })?.state,
    ).toBe('khong_thu')
    expect(publicOvertime({ ...t, overtimeMin: 0 })).toBeNull()
    expect(publicOvertime({ ...t, status: 'Hủy' })).toBeNull()
  })
})
