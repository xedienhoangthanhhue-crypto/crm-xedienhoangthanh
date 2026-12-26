import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type {
  DispatchBoard,
  OvertimeRow,
  PublicTrip,
  RoadCash,
  TripFeedRow,
  WaiveCandidate,
  WaivePending,
  WaiveRequest,
  WaiveStat,
} from '../domain/dispatch'
import {
  dayParam,
  mapBoard,
  mapPending,
  mapPublicTrip,
  mapWaiveRequests,
  overtimeReport,
  roadCashRows,
  tokenSchema,
  tripFeed,
  waiveCandidateRows,
  waiveStats,
} from '../schemas'

/** Một lần gọi RPC cho cả màn Điều xe. Không có SĐT khách (AGENTS 13). */
export async function getDispatchBoard(): Promise<DispatchBoard | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('dispatch_board')
  if (error) return null
  return mapBoard(data)
}

/** Tiền khách dọc đường lái xe đã thu, quầy chưa nhận. */
export async function getRoadCash(): Promise<RoadCash[]> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('road_cash_pending')
  if (error) return []
  const p = roadCashRows.safeParse(data ?? [])
  if (!p.success) return []
  return p.data.map((r) => ({
    code: r.code,
    amount: r.amount,
    guests: r.guests,
    routeName: r.route_name ?? '',
    status: r.status,
    createdAt: r.created_at,
    driver: r.driver ?? '',
  }))
}

/** Bù giờ hôm nay quầy còn xin miễn / giảm được (lái xe chưa thu tiền khách). */
export async function getWaiveCandidates(): Promise<WaiveCandidate[]> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('ot_waive_candidates')
  if (error) return []
  const p = waiveCandidateRows.safeParse(data ?? [])
  if (!p.success) return []
  return p.data.map((r) => ({
    code: r.code,
    cars: r.cars ?? '',
    endedAt: r.ended_at,
    minutes: r.minutes,
    amount: r.amount,
    routeName: r.route_name ?? '',
    drivers: r.drivers ?? '',
  }))
}

/** Báo cáo bù giờ trong ngày (giờ Việt Nam) để 2 quầy đối chiếu. `day` sai định dạng → hôm nay. */
export async function getOvertimeReport(day?: string): Promise<{ day: string; rows: OvertimeRow[] } | null> {
  const supabase = await createClient()
  const ok = day && dayParam.safeParse(day).success ? day : undefined
  const { data, error } = await supabase.rpc('overtime_report', ok ? { p_day: ok } : {})
  if (error) return null
  const p = overtimeReport.safeParse(data)
  if (!p.success) return null
  return {
    day: p.data.day,
    rows: p.data.rows.map((r) => ({
      code: r.code,
      routeName: r.route_name ?? '',
      cars: r.cars ?? '',
      drivers: r.drivers ?? '',
      guests: r.guests,
      vehicles: r.vehicles,
      counter: r.counter ?? '',
      endedAt: r.ended_at,
      overtimeMin: r.overtime_min,
      charged: r.charged,
      max: r.max,
      by: r.by ?? '',
      reason: r.reason ?? '',
      reconciled: r.reconciled,
    })),
  }
}

/** Bảng tin chuyến trong ngày: giờ đón, giờ trả (theo ảnh lái xe), kết quả bù giờ — cho điều hành và cả 2 quầy. */
export async function getTripFeed(day?: string): Promise<{ nowMs: number; rows: TripFeedRow[] } | null> {
  const supabase = await createClient()
  const ok = day && dayParam.safeParse(day).success ? day : undefined
  const { data, error } = await supabase.rpc('trip_feed', ok ? { p_day: ok } : {})
  if (error) return null
  const p = tripFeed.safeParse(data)
  if (!p.success) return null
  return {
    nowMs: new Date(p.data.now).getTime(),
    rows: p.data.rows.map((r) => ({
      code: r.code,
      routeName: r.route_name ?? '',
      planned: r.planned,
      cars: r.cars ?? '',
      drivers: r.drivers ?? '',
      guests: r.guests,
      vehicles: r.vehicles,
      status: r.status,
      startedAt: r.started_at,
      dropoffAt: r.dropoff_at,
      endedAt: r.ended_at,
      overtimeMin: r.overtime_min,
      charged: r.charged,
      max: r.max,
      by: r.by ?? '',
      reason: r.reason ?? '',
      waiveStatus: r.waive_status,
      waiveAmount: r.waive_amount ?? 0,
      waiveBy: r.waive_by ?? '',
      waiveDecidedBy: r.waive_decided_by ?? '',
      pickupPhotoAt: r.pickup_photo_at,
      pickupRequired: r.pickup_required,
      dropoffPlace: r.dropoff_place ?? '',
      pickupSkipReason: r.pickup_skip_reason ?? '',
      pickupScannedAt: r.pickup_scanned_at,
      groupAcceptedAt: r.group_accepted_at ?? null,
      pickupViaGallery: r.pickup_via_gallery === true,
    })),
  }
}

/** Thống kê miễn bù giờ 7 ngày theo người. Chỉ người có quyền xem báo cáo; không có quyền → null. */
export async function getWaiveStats(): Promise<{
  from: string
  to: string
  counters: WaiveStat[]
  drivers: WaiveStat[]
} | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('waive_stats', {})
  if (error) return null
  const p = waiveStats.safeParse(data)
  if (!p.success) return null
  const map = (x: (typeof p.data.counters)[number]): WaiveStat => ({
    code: x.code,
    name: x.name ?? x.code,
    trips: x.trips,
    over: x.over,
    waived: x.waived,
    waivedAmount: x.waived_amount,
    charged: x.charged,
  })
  return {
    from: p.data.from,
    to: p.data.to,
    counters: p.data.counters.map(map),
    drivers: p.data.drivers.map(map),
  }
}

/** Đề nghị miễn bù giờ đang chờ duyệt. Chỉ người có quyền duyệt đọc được; không có quyền → rỗng. */
export async function getWaivePending(): Promise<WaivePending[]> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('waive_pending')
  if (error) return []
  return mapPending(data)
}

/** Yêu cầu hủy bù giờ đã gửi và câu trả lời (0130). Quầy xem tối đa 7 ngày; yêu cầu còn chờ thì ngày nào cũng có. */
export async function getWaiveRequests(days = 7): Promise<WaiveRequest[]> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('waive_history', { p_days: days })
  if (error) return []
  return mapWaiveRequests(data)
}

/** Trang khách quét QR: chỉ giờ đón/trả, số phút và tiền bù giờ — không tên, SĐT, lái xe. Mã sai → null. */
export async function getPublicTrip(token: string): Promise<PublicTrip | null> {
  if (!tokenSchema.safeParse(token).success) return null
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('public_trip_status', { p_token: token })
  if (error || !data) return null
  return mapPublicTrip(data)
}
