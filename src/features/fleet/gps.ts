import 'server-only'
import { z } from 'zod'
import type { GpsCar, GpsPayload } from './domain/fleet'

/** Lấy vị trí xe từ GoTrack (Anh Minh GPS). Mã API chỉ ở biến môi trường máy chủ, không bao giờ xuống trình duyệt. */
const CACHE_MS = 15_000
const FAIL_COOLDOWN_MS = 30_000
const TIMEOUT_MS = 8_000

const goTrackVehicle = z.object({
  name: z.union([z.string(), z.number()]).optional(),
  numberPlate: z.string().nullish(),
  lat: z.union([z.number(), z.string()]),
  lng: z.union([z.number(), z.string()]),
  speed: z.union([z.number(), z.string()]).nullish(),
  status: z.string().nullish(),
  statusDuration: z.union([z.number(), z.string()]).nullish(),
  dayDistance: z.union([z.number(), z.string()]).nullish(),
  updatetimeGPS: z.union([z.number(), z.string()]).nullish(),
})
const goTrackResponse = z.object({ result: z.array(goTrackVehicle).default([]) })

class GpsError extends Error {
  constructor(
    message: string,
    readonly httpStatus: number,
  ) {
    super(message)
  }
}

type State = {
  cache: { at: number; cars: GpsCar[] } | null
  byCode: Map<string, GpsCar>
  lastFail: number
  lastFailMsg: string
  pending: Promise<GpsCar[]> | null
  accounts: GpsPayload['accounts']
}
const state: State = {
  cache: null,
  byCode: new Map(),
  lastFail: 0,
  lastFailMsg: '',
  pending: null,
  accounts: [],
}

function apiKeys(): string[] {
  return Object.keys(process.env)
    .filter((k) => /^GPS_APIKEY(_\d+)?$/.test(k))
    .sort()
    .map((k) => process.env[k] ?? '')
    .filter(Boolean)
}

const num = (v: unknown): number => {
  const n = Number(v)
  return Number.isFinite(n) ? n : 0
}

function toCar(v: z.infer<typeof goTrackVehicle>): GpsCar {
  return {
    code: String(v.name ?? '').trim(),
    plate: v.numberPlate ?? '',
    lat: Number(v.lat),
    lng: Number(v.lng),
    speed: num(v.speed),
    status: v.status ?? '',
    statusSec: num(v.statusDuration),
    dayKm: num(v.dayDistance),
    at: num(v.updatetimeGPS) * 1000,
  }
}

async function loadAccount(key: string): Promise<GpsCar[]> {
  const url = `https://gps.gotrack.vn/api/v1/tracking-vehicles?apikey=${encodeURIComponent(key)}&vehiclePlates=`
  const r = await fetch(url, {
    headers: { Accept: 'application/json' },
    signal: AbortSignal.timeout(TIMEOUT_MS),
    cache: 'no-store',
  })
  if (!r.ok) throw new GpsError(`GoTrack trả lỗi ${r.status}`, 502)
  const parsed = goTrackResponse.safeParse(await r.json())
  // GoTrack không báo lỗi khi mã sai, chỉ trả danh sách rỗng
  if (!parsed.success || parsed.data.result.length === 0)
    throw new GpsError('Mã GPS không đúng hoặc tài khoản không có xe', 502)
  return parsed.data.result
    .map(toCar)
    .filter((c) => c.code && Number.isFinite(c.lat) && Number.isFinite(c.lng))
}

async function loadCars(): Promise<GpsCar[]> {
  const keys = apiKeys()
  if (keys.length === 0) throw new GpsError('Chưa cài GPS_APIKEY trên máy chủ', 503)
  // Gọi LẦN LƯỢT từng tài khoản (gọi song song dễ bị GoTrack chặn 429)
  const list: ({ ok: true; cars: GpsCar[] } | { ok: false; error: GpsError })[] = []
  for (const k of keys) {
    try {
      list.push({ ok: true, cars: await loadAccount(k.trim()) })
    } catch (e) {
      list.push({
        ok: false,
        error: e instanceof GpsError ? e : new GpsError('Không kết nối được GoTrack', 502),
      })
    }
  }
  state.accounts = list.map((x, i) => ({
    account: i + 1,
    ok: x.ok,
    cars: x.ok ? x.cars.length : 0,
    ...(x.ok ? {} : { error: x.error.message }),
  }))
  const okAccounts = list.filter((x): x is { ok: true; cars: GpsCar[] } => x.ok)
  if (okAccounts.length === 0) {
    const firstErr = list.find((x): x is { ok: false; error: GpsError } => !x.ok)
    throw firstErr?.error ?? new GpsError('GoTrack đang lỗi', 502)
  }
  // Xe của tài khoản đang lỗi: GIỮ vị trí cũ (không mất xe)
  for (const a of okAccounts) for (const c of a.cars) state.byCode.set(c.code, c)
  return [...state.byCode.values()]
}

/** Vị trí các xe: cache 15 giây; lỗi thì nghỉ 30 giây (kể cả khi chưa có dữ liệu). */
export async function getGps(): Promise<{ status: number; body: GpsPayload | { error: string } }> {
  const now = Date.now()
  const fresh = state.cache && now - state.cache.at <= CACHE_MS
  const cooling = !fresh && state.lastFail > 0 && now - state.lastFail < FAIL_COOLDOWN_MS
  const staleBody = (): GpsPayload | null =>
    state.cache ? { at: state.cache.at, cars: state.cache.cars, stale: true, accounts: state.accounts } : null
  if (cooling) {
    const s = staleBody()
    return s
      ? { status: 200, body: s }
      : { status: 502, body: { error: state.lastFailMsg || 'GoTrack đang lỗi, thử lại sau' } }
  }
  try {
    if (!fresh) {
      state.pending ??= loadCars().finally(() => {
        state.pending = null
      })
      state.cache = { at: Date.now(), cars: await state.pending }
      state.lastFail = 0
    }
    const c = state.cache
    if (!c) return { status: 502, body: { error: 'GoTrack đang lỗi, thử lại sau' } }
    return { status: 200, body: { at: c.at, cars: c.cars, stale: false, accounts: state.accounts } }
  } catch (e) {
    state.lastFail = Date.now()
    state.lastFailMsg = e instanceof Error ? e.message : 'GoTrack đang lỗi'
    const s = staleBody()
    if (s) return { status: 200, body: s }
    return { status: e instanceof GpsError ? e.httpStatus : 500, body: { error: state.lastFailMsg } }
  }
}
