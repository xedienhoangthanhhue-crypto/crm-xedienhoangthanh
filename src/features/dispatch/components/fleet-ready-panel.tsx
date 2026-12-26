'use client'

import { type GpsWhere, gpsByCode, gpsLost, gpsWhere, useGps } from '@/features/fleet'
import { type DispatchBoard, returnEta, returningMinutes } from '../domain/dispatch'

const GPS_POLL_MS = 20_000
const TONE: Record<GpsWhere['kind'], string> = {
  home: 'text-emerald-700',
  place: 'text-blue-800',
  away: 'text-slate-900',
  lost: 'text-rose-700',
}

/**
 * Đội xe ở màn Điều xe. Xe vừa trả khách: GPS cho biết đã về tới bãi chưa, còn cách bao xa.
 * GPS lỗi hoặc xe không có GPS thì giữ cách cũ (giờ dự kiến theo điểm trả khách).
 */
export function FleetReadyPanel({
  fleet,
  nowMs,
  canGps,
}: {
  fleet: DispatchBoard['fleet']
  nowMs: number
  canGps: boolean
}) {
  const { gps, error } = useGps(GPS_POLL_MS, canGps)
  const lost = error !== '' || (gps !== null && gpsLost(gps.at, nowMs, gps.stale))
  const byCode = gps && !lost ? gpsByCode(gps.cars) : null

  const rows = fleet
    .map((c, i) => {
      const back = c.status === 'Sẵn sàng' ? returningMinutes(c.location, nowMs) : null
      const where =
        c.status === 'Sẵn sàng'
          ? gpsWhere(byCode?.get(c.code), back === null ? null : nowMs - (back + 1) * 60_000, nowMs)
          : null
      // xe vừa trả khách đã về bãi → xe đang về (gần bãi trước) → xe mất tín hiệu → còn lại giữ thứ tự
      const rank = back === null ? 3 : where?.kind === 'home' ? 0 : where?.kind === 'lost' ? 2 : 1
      return { c, i, back, where, rank }
    })
    .sort(
      (a, b) =>
        a.rank - b.rank ||
        (a.rank === 1 && a.where && b.where ? a.where.meters - b.where.meters : 0) ||
        (b.back ?? 0) - (a.back ?? 0) ||
        a.i - b.i,
    )

  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <h3 className="text-sm font-bold text-slate-900">Đội xe sẵn sàng tại bến</h3>
      <p className={`mb-3 text-[11px] ${lost ? 'font-semibold text-rose-700' : 'text-slate-500'}`}>
        {!canGps
          ? 'Giờ về bãi là giờ dự kiến theo điểm trả khách.'
          : lost
            ? '⚠ GPS đang mất kết nối, tạm hiện giờ dự kiến.'
            : gps
              ? '📡 Vị trí theo GPS trên xe, tự cập nhật 20 giây một lần.'
              : 'Đang lấy vị trí xe…'}
      </p>
      <div className="space-y-2.5">
        {rows.map(({ c, back, where }) => {
          const name = (
            <div className="font-bold text-slate-900">
              {c.code}
              {c.driver && <span className="font-normal text-slate-500"> · {c.driver}</span>}
            </div>
          )
          const gpsLine = where && (
            <div className={`text-[12px] font-extrabold ${TONE[where.kind]}`}>📡 {where.text}</div>
          )
          if (back !== null) {
            const home = where?.kind === 'home'
            const elsewhere = where?.kind === 'place'
            const eta = home || elsewhere ? null : returnEta(c.location, nowMs)
            return (
              <div
                key={c.code}
                className={`p-2.5 rounded-lg border flex items-center justify-between gap-2 text-xs ${home ? 'border-emerald-400 bg-emerald-50' : 'border-amber-300 bg-amber-50'}`}
              >
                <div>
                  {name}
                  <div
                    className={`text-[11px] font-semibold ${home ? 'text-emerald-800' : 'text-amber-800'}`}
                  >
                    Đã trả khách {back ? `${back} phút trước` : 'vừa xong'} · Pin {c.battery ?? '—'}%
                  </div>
                  {gpsLine}
                  {eta && (!where || eta.left > 0) && (
                    <div
                      className={`text-amber-900 ${where ? 'text-[11px] font-semibold' : 'text-[12px] font-extrabold'}`}
                    >
                      Dự kiến về bãi lúc {eta.at} {eta.left > 0 ? `(còn ${eta.left} phút)` : '(sắp tới)'}
                    </div>
                  )}
                </div>
                <span
                  className={`shrink-0 px-2 py-0.5 rounded-full text-[10px] font-bold ${home ? 'bg-emerald-600 text-white' : elsewhere ? 'bg-blue-600 text-white' : 'bg-amber-400 text-slate-900'}`}
                >
                  {home ? '✅ Đã về bãi' : elsewhere ? '🅿️ Ở bãi khác' : '🔙 Đang về bãi'}
                </span>
              </div>
            )
          }
          // quá 30 phút, máy chủ vẫn còn chữ "Đang về bãi…" nhưng GPS thấy xe ở bãi rồi thì ghi theo GPS
          const at = where?.kind === 'home' && c.location.startsWith('Đang về bãi') ? 'Bãi xe' : c.location
          const onBreak = c.status === 'Sẵn sàng' && c.driverState === 'tam_nghi'
          const badge = onBreak
            ? 'bg-slate-200 text-slate-700'
            : c.status === 'Sẵn sàng'
              ? 'bg-emerald-100 text-emerald-800'
              : c.status === 'Đang chạy'
                ? 'bg-blue-100 text-blue-800'
                : c.status === 'Đang sạc'
                  ? 'bg-amber-100 text-amber-800'
                  : 'bg-rose-100 text-rose-800'
          return (
            <div
              key={c.code}
              className="p-2.5 rounded-lg border border-slate-200 flex items-center justify-between gap-2 text-xs"
            >
              <div>
                {name}
                <div className="text-[11px] text-slate-500">
                  {at} · Pin {c.battery ?? '—'}%
                </div>
                {where?.kind !== 'lost' && gpsLine}
              </div>
              <span className={`shrink-0 px-2 py-0.5 rounded-full text-[10px] font-semibold ${badge}`}>
                {onBreak ? '☕ Tạm nghỉ' : c.status}
              </span>
            </div>
          )
        })}
      </div>
    </div>
  )
}
