import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { OvertimeRate } from '@/shared/lib/overtime-rate'
import type { DriverBoard } from '../domain/board'
import type {
  CarChoice,
  DriverEvent,
  DriverHome,
  OvertimeDue,
  RoadRoute,
  WaitingTicket,
} from '../domain/driver'
import { EMPTY_GROUP_PANEL, type GroupPanel } from '../domain/group-panel'
import {
  boardPayload,
  carRows,
  duePayload,
  eventRows,
  groupPanelPayload,
  mapHome,
  rosterRows,
  waitingPayload,
} from '../schemas'

/** Một lần gọi RPC cho cả màn lái xe và bảng hàng lượt (4G). Không có SĐT khách. */
export async function getDriverHome(): Promise<DriverHome | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_home')
  if (error) return null
  return mapHome(data)
}

/** Đủ xe đang dùng cho ô chọn xe, ghi rõ ai giữ. Lỗi → chỉ còn xe trống như trước. */
export async function getCarChoices(canSelf: boolean, home: DriverHome): Promise<CarChoice[]> {
  if (!canSelf) return []
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_cars')
  const p = carRows.safeParse(data)
  if (error || !p.success)
    return home.cars.map((code) => ({
      code,
      mine: code === home.me?.carCode,
      holder: '',
      busy: false,
      repair: false,
    }))
  return p.data.map((c) => ({ ...c, holder: c.holder ?? '' }))
}

/** Tiền bù giờ lái xe còn phải thu. Không có quyền / lỗi → danh sách rỗng. */
export async function getOvertimeDue(canSelf: boolean): Promise<OvertimeDue> {
  const empty: OvertimeDue = { rows: [], bank: null }
  if (!canSelf) return empty
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_ot_due')
  const p = duePayload.safeParse(data)
  if (error || !p.success) return empty
  const b = p.data.bank
  return {
    rows: p.data.rows.map((r) => ({
      code: r.code,
      routeName: r.route_name,
      minutes: r.minutes,
      amount: r.amount,
      pendingApproval: r.pending_approval,
    })),
    bank:
      b?.bank_code && b.bank_acc
        ? { bankCode: b.bank_code, bankAcc: b.bank_acc, bankName: b.bank_name ?? '' }
        : null,
  }
}

/** Bảng giá bù giờ để máy lái xe hiện số tiền tạm tính. Lỗi → rỗng, màn hình chỉ hiện số phút. */
export async function getOvertimeRates(): Promise<OvertimeRate[]> {
  const supabase = await createClient()
  const { data } = await supabase.from('overtime_rates').select('from_min,amount').order('from_min')
  return ((data ?? []) as { from_min: number; amount: number }[]).map((r) => ({
    fromMin: r.from_min,
    amount: r.amount,
  }))
}

/** Công tắc kiểm tra vị trí điểm danh (app_settings.depot_check). Mặc định bật khi chưa cài. */
export async function getLocationCheck(): Promise<boolean> {
  const supabase = await createClient()
  const { data } = await supabase.from('app_settings').select('value').eq('key', 'depot_check').maybeSingle()
  return (data?.value ?? 'on') !== 'off'
}

/** Công tắc bắt điểm danh trước khi nhận xe (app_settings.driver_need_checkin). Mặc định bật; '0' là tắt (để test). */
export async function getNeedCheckin(): Promise<boolean> {
  const supabase = await createClient()
  const { data } = await supabase
    .from('app_settings')
    .select('value')
    .eq('key', 'driver_need_checkin')
    .maybeSingle()
  return (data?.value ?? '1') !== '0'
}

export async function getDriverExtras(canSelf: boolean): Promise<{
  events: DriverEvent[]
  roster: { code: string; name: string }[]
  routes: RoadRoute[]
}> {
  const supabase = await createClient()
  const [ev, ro, rt] = await Promise.all([
    supabase.rpc('driver_events_today'),
    canSelf ? supabase.rpc('driver_roster') : Promise.resolve({ data: [] }),
    canSelf
      ? supabase.from('routes').select('code,name,price').eq('active', true).order('code')
      : Promise.resolve({ data: [] }),
  ])
  const events = eventRows.safeParse(ev.data ?? [])
  const roster = rosterRows.safeParse(ro.data ?? [])
  return {
    events: events.success
      ? events.data.map((e) => ({
          id: e.id,
          at: e.at,
          staffCode: e.staff_code,
          fullName: e.full_name ?? e.staff_code,
          kind: e.kind,
          carCode: e.car_code ?? '',
          ok: e.ok,
          data: e.data ?? {},
          status: e.status,
          orderCode: e.order_code ?? '',
          handledBy: e.handled_by ?? '',
        }))
      : [],
    roster: roster.success ? roster.data.map((r) => ({ code: r.code, name: r.full_name })) : [],
    routes: ((rt.data ?? []) as RoadRoute[]).map((r) => ({ code: r.code, name: r.name, price: r.price })),
  }
}

/** Đoàn nhiều xe: danh sách lái xe để mời, lời mời gửi tới tôi, trả lời của người được mời. Không SĐT. */
export async function getGroupPanel(canSelf: boolean): Promise<GroupPanel> {
  if (!canSelf) return EMPTY_GROUP_PANEL
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_group_panel')
  const p = groupPanelPayload.safeParse(data)
  if (error || !p.success) return EMPTY_GROUP_PANEL
  const d = p.data
  return {
    pick: d.pick
      ? {
          orderCode: d.pick.order_code,
          remaining: d.pick.remaining,
          pending: d.pick.pending,
          free: d.pick.free,
          candidates: d.pick.candidates,
        }
      : null,
    incoming: d.incoming.map((i) => ({
      id: i.id,
      fromName: i.from_name,
      routeName: i.route_name ?? '',
      expiresAt: i.expires_at,
    })),
    team: d.team,
    outgoing: d.outgoing.map((o) => ({ id: o.id, toName: o.to_name, status: o.status })),
  }
}

/** Khách đang chờ xe, xếp theo giờ mua vé (chờ lâu nhất trước). SĐT đã che. */
export async function getWaitingTickets(canSelf: boolean): Promise<WaitingTicket[]> {
  if (!canSelf) return []
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_waiting')
  const p = waitingPayload.safeParse(data)
  if (error || !p.success) return []
  return p.data.rows.map((r) => ({
    code: r.code,
    customer: r.customer ?? 'Khách lẻ',
    guests: r.guests,
    routeName: r.route_name ?? '',
    pickup: r.pickup ?? '',
    createdAt: r.created_at,
    phone: r.phone ?? '',
    groupSeq: r.group_seq,
    groupSize: r.group_size,
    groupId: r.group_id ?? null,
  }))
}

/** Bảng giám sát chéo: xe đang chở khách + chuyến đã chạy trong ngày. Không có SĐT / tiền / toạ độ. */
export async function getDriverBoard(): Promise<DriverBoard | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('driver_board')
  const p = boardPayload.safeParse(data)
  if (error || !p.success) return null
  const d = p.data
  return {
    now: d.now,
    me: d.me ?? '',
    running: d.running.map((r) => ({
      staffCode: r.staff_code,
      fullName: r.full_name ?? r.staff_code,
      team: r.team ?? '',
      carCode: r.car_code ?? '—',
      routeName: r.route_name ?? '',
      durationMin: r.duration_min,
      guests: r.guests,
      startedAt: r.started_at,
      dropoffPlace: r.dropoff_place,
      returnMin: r.return_min,
      viaGallery: r.via_gallery === true,
    })),
    trips: d.trips.map((t) => ({
      staffCode: t.staff_code,
      fullName: t.full_name ?? t.staff_code,
      carCode: t.car_code ?? '—',
      routeName: t.route_name ?? '',
      guests: t.guests,
      startedAt: t.started_at,
      dropoffAt: t.dropoff_at,
      dropoffPlace: t.dropoff_place,
      status: t.status,
      viaGallery: t.via_gallery === true,
    })),
  }
}

/** Xe của tôi đang mang nhãn "Đang về bãi" (vừa trả khách, chưa báo tới bãi). Chỉ đọc vị trí xe, không SĐT. */
export async function getCarReturning(carCode: string | null): Promise<boolean> {
  if (!carCode) return false
  const supabase = await createClient()
  const { data } = await supabase.from('vehicles').select('location').eq('code', carCode).maybeSingle()
  return typeof data?.location === 'string' && data.location.startsWith('Đang về bãi')
}
