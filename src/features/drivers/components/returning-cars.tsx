'use client'

import { type CarWherePayload, gpsLost, whereSince } from '@/shared/lib/car-where'
import { useGpsFeed } from '@/shared/lib/use-gps-feed'
import { WhereLine } from '@/shared/ui/where-line'
import { type DriverBoard, returningTrips } from '../domain/board'

const GPS_POLL_MS = 20_000

/** Xe vừa trả khách: đã về bãi chưa, còn cách bao xa. Lái xe nhìn để tự thống nhất ai đón trước. Không có toạ độ. */
export function ReturningCars({ board, nowMs }: { board: DriverBoard; nowMs: number }) {
  const { gps, error } = useGpsFeed<CarWherePayload>('/api/gps/ve-bai', GPS_POLL_MS)
  const lost = error !== '' || (gps !== null && gpsLost(gps.at, nowMs, gps.stale))
  const byCode = gps && !lost ? new Map(gps.cars.map((w) => [w.code, w])) : null
  const rows = returningTrips(board, nowMs)
    .map((t) => ({ t, where: whereSince(byCode?.get(t.carCode), t.dropMs, nowMs) }))
    // xe đã về bãi lên đầu; trong mỗi nhóm, trả khách lâu nhất đứng trước
    .sort((a, b) => Number(b.where?.kind === 'home') - Number(a.where?.kind === 'home'))

  return (
    <section className="space-y-2">
      <h2 className="font-bold text-slate-800">🅿️ Xe vừa trả khách ({rows.length})</h2>
      {lost && (
        <p className="text-sm font-semibold text-rose-700">
          ⚠ GPS đang mất kết nối, chưa biết xe đã về bãi chưa.
        </p>
      )}
      {rows.length === 0 && (
        <p className="rounded-2xl bg-white border border-slate-200 p-4 text-slate-600">
          Chưa có xe nào vừa trả khách.
        </p>
      )}
      {rows.map(({ t, where }) => {
        const home = where?.kind === 'home'
        return (
          <div
            key={t.carCode}
            className={`rounded-2xl border-2 p-3 ${home ? 'border-emerald-400 bg-emerald-50' : 'border-amber-300 bg-amber-50'} ${t.staffCode === board.me ? 'ring-2 ring-slate-900' : ''}`}
          >
            <div className="flex items-center justify-between gap-2">
              <div className="text-base font-extrabold text-slate-900">
                Xe {t.carCode} · {t.fullName}
                {t.staffCode === board.me ? ' (bạn)' : ''}
              </div>
              {where && where.kind !== 'lost' && (
                <span
                  className={`shrink-0 rounded-full px-2 py-0.5 text-xs font-bold ${home ? 'bg-emerald-600 text-white' : where.kind === 'place' ? 'bg-blue-600 text-white' : 'bg-amber-400 text-slate-900'}`}
                >
                  {home ? '✅ Đã về bãi' : where.kind === 'place' ? '🅿️ Ở bãi khác' : '🔙 Chưa về bãi'}
                </span>
              )}
            </div>
            <div className="text-sm text-slate-700">
              Trả khách {t.ago ? `${t.ago} phút trước` : 'vừa xong'}
              {t.dropoffPlace ? ` tại ${t.dropoffPlace}` : ''}
            </div>
            {byCode && <WhereLine where={where} className="text-sm" />}
          </div>
        )
      })}
    </section>
  )
}
