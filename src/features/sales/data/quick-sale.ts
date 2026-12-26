import 'server-only'
import { getWaiveRequests } from '@/features/dispatch/server'
import { createClient } from '@/lib/supabase/server'
import { todayVn } from '@/shared/lib/today-vn'
import type { Bank } from '../domain/receipt'
import type { QuickSaleData } from '../domain/types'
import { mapOvertimeDone, mapOvertimeDue } from '../schemas'

type RouteRow = { code: string; name: string; price: number; duration_min: number | null }
type RunningRow = {
  code: string
  route_code: string
  guests: number
  vehicle_codes: string | null
  started_at: string | null
  paid: boolean
  payment_method: string | null
  driver_codes: string | null
}
type WaitingRow = {
  code: string
  customer_name: string | null
  vehicles_needed: number
  created_at: string
  driver_codes: string | null
}

export async function getQuickSaleData(): Promise<QuickSaleData> {
  const supabase = await createClient()
  const day = todayVn()
  const [
    routes,
    running,
    waiting,
    ready,
    queue,
    ctvs,
    settings,
    unprintedRes,
    otDue,
    otDone,
    otRates,
    waiveRequests,
  ] = await Promise.all([
    supabase.from('routes').select('code,name,price,duration_min').eq('active', true).order('code'),
    supabase
      .from('orders')
      .select('code,route_code,guests,vehicle_codes,started_at,paid,payment_method,driver_codes')
      .eq('status', 'Đang chạy')
      .order('started_at'),
    supabase
      .from('orders')
      .select('code,customer_name,vehicles_needed,created_at,driver_codes')
      .eq('status', 'Chờ điều xe')
      // qua ngày là dọn: đơn chờ của ngày trước không hiện (0112)
      .gte('created_at', `${day}T00:00:00+07:00`)
      .order('created_at'),
    supabase.from('vehicles').select('code', { count: 'exact', head: true }).eq('status', 'Sẵn sàng'),
    supabase.from('driver_status').select('staff_code,state,car_code').eq('day', day),
    supabase
      .from('staff')
      .select('code,full_name')
      .eq('active', true)
      .in('role', ['ctv', 'kinh_doanh'])
      .order('code'),
    supabase.from('app_settings').select('key,value').in('key', ['bank_code', 'bank_acc', 'bank_name']),
    supabase.rpc('tickets_unprinted'),
    supabase.rpc('ot_pending'),
    supabase.rpc('ot_collected_today'),
    supabase.from('overtime_rates').select('from_min,amount').order('from_min'),
    getWaiveRequests(1),
  ])

  const routeRows = (routes.data ?? []) as RouteRow[]
  const routeByCode = new Map(routeRows.map((r) => [r.code, r]))
  const queueRows = (queue.data ?? []) as { staff_code: string; state: string; car_code: string | null }[]
  const set = new Map(
    ((settings.data ?? []) as { key: string; value: string }[]).map((s) => [s.key, s.value]),
  )
  const bankCode = set.get('bank_code') ?? ''
  const bankAcc = set.get('bank_acc') ?? ''
  const bank: Bank | null =
    bankCode && bankAcc ? { bankCode, bankAcc, bankName: set.get('bank_name') ?? '' } : null

  // Tên lái xe theo ngày: ưu tiên người đang giữ đơn; không có thì lấy người nhận xe đó trong ngày (driver_status)
  const carDriver = new Map(
    queueRows.filter((r) => r.car_code).map((r) => [r.car_code as string, r.staff_code]),
  )
  const splitCodes = (s: string | null) =>
    (s ?? '')
      .split(',')
      .map((x) => x.trim())
      .filter(Boolean)
  const runningRows = (running.data ?? []) as RunningRow[]
  const waitingRows = (waiting.data ?? []) as WaitingRow[]
  const wanted = new Set<string>()
  for (const o of runningRows) {
    const own = splitCodes(o.driver_codes)
    if (own.length) for (const c of own) wanted.add(c)
    else {
      const d = carDriver.get((o.vehicle_codes ?? '').trim())
      if (d) wanted.add(d)
    }
  }
  for (const o of waitingRows) for (const c of splitCodes(o.driver_codes)) wanted.add(c)
  const names = new Map<string, string>()
  if (wanted.size > 0) {
    const { data: st } = await supabase
      .from('staff')
      .select('code,full_name')
      .in('code', [...wanted])
    for (const s of (st ?? []) as { code: string; full_name: string }[]) names.set(s.code, s.full_name)
  }
  const nameOf = (codes: string[]) => codes.map((c) => names.get(c) ?? c).join(', ')

  return {
    routes: routeRows.map((r) => ({
      code: r.code,
      name: r.name,
      price: r.price,
      durationMin: r.duration_min,
    })),
    running: runningRows.map((o) => ({
      code: o.code,
      routeName: routeByCode.get(o.route_code)?.name ?? o.route_code,
      durationMin: routeByCode.get(o.route_code)?.duration_min ?? null,
      guests: o.guests,
      vehicleCodes: o.vehicle_codes ?? '',
      startedAt: o.started_at,
      paid: o.paid,
      paymentMethod: o.payment_method ?? '',
      driverNames: (() => {
        const own = splitCodes(o.driver_codes)
        if (own.length) return nameOf(own)
        const d = carDriver.get((o.vehicle_codes ?? '').trim())
        return d ? nameOf([d]) : ''
      })(),
    })),
    waiting: waitingRows.map((o) => ({
      code: o.code,
      customerName: o.customer_name ?? 'Khách lẻ',
      vehicles: o.vehicles_needed,
      createdAt: o.created_at,
      driverCodes: o.driver_codes ?? '',
      driverNames: nameOf(splitCodes(o.driver_codes)),
    })),
    readyCars: ready.count ?? 0,
    // lái xe đã vào ca + nhận xe, đang rảnh (quét QR trên vé là nhận chuyến)
    queueSize: queueRows.filter((q) => (q.state === 'nghi' || q.state === 'cho') && q.car_code).length,
    nowMs: Date.now(),
    ctvs: ((ctvs.data ?? []) as { code: string; full_name: string }[]).map((c) => ({
      code: c.code,
      name: c.full_name,
    })),
    bank,
    unprinted: (
      (unprintedRes.data ?? []) as {
        code: string
        created_at: string
        route_name: string | null
        guests: number
        status: string
      }[]
    ).map((u) => ({
      code: u.code,
      createdAt: u.created_at,
      routeName: u.route_name ?? '',
      guests: u.guests,
      status: u.status,
    })),
    overtimeDue: mapOvertimeDue(otDue.data),
    overtimeDone: mapOvertimeDone(otDone.data),
    waiveRequests,
    overtimeRates: ((otRates.data ?? []) as { from_min: number; amount: number }[]).map((r) => ({
      fromMin: r.from_min,
      amount: r.amount,
    })),
  }
}
