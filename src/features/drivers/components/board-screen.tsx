'use client'

import Link from 'next/link'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { type DriverBoard, expectedBackMs, progress, tripMinutes } from '../domain/board'
import { ReturningCars } from './returning-cars'
import { TripCountdown } from './trip-countdown'
import { TripLookup } from './trip-lookup'
import { useNow } from './use-driver-live'

const hm = (iso: string | null) => (iso ? formatTimeDate(iso).slice(0, 5) : '—')

/**
 * Lái xe giám sát chéo nhau: ai đang chở khách, đi lúc nào, còn bao lâu, trả ở đâu, và các chuyến đã chạy trong ngày.
 * Không có SĐT / tên khách / tiền / toạ độ.
 */
export function BoardScreen({ board }: { board: DriverBoard }) {
  useLiveRefresh(15000)
  const nowMs = useNow(board.now)
  // gom chuyến trong ngày theo lái xe
  const byDriver = new Map<string, { name: string; rows: DriverBoard['trips'] }>()
  for (const t of board.trips) {
    const g = byDriver.get(t.staffCode) ?? { name: t.fullName, rows: [] }
    g.rows.push(t)
    byDriver.set(t.staffCode, g)
  }
  return (
    <div className="space-y-4 max-w-3xl mx-auto">
      <div className="flex items-center justify-between gap-2">
        <h1 className="text-xl font-extrabold text-slate-900">
          👀 Xe đang chạy, xe về bãi & chuyến trong ngày
        </h1>
        <Link href="/lai-xe" className="px-3 py-2 rounded-xl bg-slate-800 text-white text-sm font-bold">
          ← Về hàng lượt
        </Link>
      </div>

      <TripLookup />

      <section className="space-y-2">
        <h2 className="font-bold text-slate-800">🚗 Đang chở khách ({board.running.length})</h2>
        {board.running.length === 0 && (
          <p className="rounded-2xl bg-white border border-slate-200 p-4 text-slate-600">
            Chưa có xe nào đang chạy.
          </p>
        )}
        {board.running.map((t) => {
          const { ran, left, leftSec } = progress(t, nowMs)
          const back = expectedBackMs(t, nowMs)
          const over = left !== null && left < 0
          const mine = t.staffCode === board.me
          return (
            <div
              key={t.staffCode}
              className={`rounded-2xl border-2 p-4 space-y-1 ${t.viaGallery ? 'bg-violet-50 border-violet-500 border-dashed' : over ? 'bg-rose-50 border-rose-400' : 'bg-blue-50 border-blue-300'} ${mine ? 'ring-2 ring-slate-900' : ''}`}
            >
              <div className="flex items-baseline justify-between gap-2">
                <div className="text-lg font-extrabold text-slate-900">
                  Xe {t.carCode} · {t.fullName}
                  {mine ? ' (bạn)' : ''}
                </div>
                <div className="text-sm text-slate-600">👥 {t.guests} khách</div>
              </div>
              {t.viaGallery && (
                <div className="inline-block rounded-lg bg-violet-600 px-2 py-0.5 text-xs font-bold text-white">
                  📷 Nhận chuyến bằng ảnh thư viện
                </div>
              )}
              <div className="text-sm text-slate-700">
                {t.routeName} · đi lúc <b>{hm(t.startedAt)}</b> · đã chạy {ran} phút
              </div>
              {leftSec !== null && <TripCountdown seconds={leftSec} className="text-2xl" />}
              <div className="text-sm">
                📍 Trả khách:{' '}
                {t.dropoffPlace ? (
                  <b>{t.dropoffPlace}</b>
                ) : (
                  <span className="text-slate-500">sẽ hiện khi lái xe báo đã trả khách</span>
                )}
                {back !== null && (
                  <span className="ml-2 font-bold text-amber-800">
                    · về bãi dự kiến {hm(new Date(back).toISOString())}
                  </span>
                )}
              </div>
            </div>
          )
        })}
      </section>

      <ReturningCars board={board} nowMs={nowMs} />

      <section className="space-y-2">
        <h2 className="font-bold text-slate-800">📋 Các chuyến hôm nay</h2>
        {byDriver.size === 0 && (
          <p className="rounded-2xl bg-white border border-slate-200 p-4 text-slate-600">
            Hôm nay chưa có chuyến nào.
          </p>
        )}
        {[...byDriver.entries()].map(([code, g]) => (
          <details
            key={code}
            className="rounded-2xl bg-white border border-slate-200"
            open={code === board.me}
          >
            <summary className="cursor-pointer p-3 font-bold text-slate-900">
              {g.name}
              {code === board.me ? ' (bạn)' : ''} · {g.rows.length} chuyến
            </summary>
            <ul className="divide-y divide-slate-100 text-sm">
              {g.rows.map((t) => {
                const m = tripMinutes(t)
                return (
                  <li
                    key={`${t.staffCode}-${t.startedAt}`}
                    className={`p-3 flex flex-wrap items-center justify-between gap-1 ${t.viaGallery ? 'bg-violet-50' : ''}`}
                  >
                    <span>
                      <b>{hm(t.startedAt)}</b> · Xe {t.carCode} · {t.routeName} · {t.guests} khách
                      {t.viaGallery ? (
                        <b className="ml-1 rounded bg-violet-600 px-1.5 py-0.5 text-xs text-white">
                          📷 ảnh thư viện
                        </b>
                      ) : null}
                    </span>
                    <span className="text-slate-700">
                      {t.status === 'Đang chạy'
                        ? '🚗 đang chạy'
                        : `✅ trả lúc ${hm(t.dropoffAt)}${m !== null ? ` (${m} phút)` : ''}`}
                      {t.dropoffPlace ? ` · ${t.dropoffPlace}` : ''}
                    </span>
                  </li>
                )
              })}
            </ul>
          </details>
        ))}
      </section>
    </div>
  )
}
