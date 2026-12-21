'use client'

import { useEffect, useState } from 'react'
import { useShowMore } from '@/shared/lib/use-show-more'
import { ShowMore } from '@/shared/ui/show-more'
import { isRoadPay } from '../domain/receipt'
import { minutesLeft, minutesSince } from '../domain/sale'
import type { QuickSaleData } from '../domain/types'
import { UnprintedPanel } from './unprinted-panel'

/** Cột phải màn Bán nhanh: xe đang chạy (đếm ngược, quá giờ đỏ) và đơn đang chờ xe. */
export function QuickSaleLists({ data }: { data: QuickSaleData }) {
  // Lấy giờ máy chủ làm mốc ban đầu: server và client vẽ giống nhau (không lỗi hydrate #418)
  const [now, setNow] = useState(data.nowMs)
  useEffect(() => {
    setNow(Date.now())
    const t = setInterval(() => setNow(Date.now()), 30000)
    return () => clearInterval(t)
  }, [])

  const running = data.running
    .map((o) => ({ o, left: minutesLeft(o.startedAt, o.durationMin, now) }))
    .sort((a, b) => (a.left ?? 999) - (b.left ?? 999))

  const runningMore = useShowMore(running)
  const waitingMore = useShowMore(data.waiting)

  return (
    <div className="space-y-3">
      <UnprintedPanel tickets={data.unprinted} />
      <div className="bg-white rounded-xl border border-slate-200 overflow-hidden">
        <div className="px-4 py-2.5 bg-blue-50 border-b border-blue-100 text-sm font-bold text-blue-900">
          🚗 Xe đang chạy
        </div>
        <div className="p-3 space-y-2">
          {running.length === 0 && (
            <div className="text-center text-xs text-slate-500 py-4">Chưa có xe nào đang chạy.</div>
          )}
          {runningMore.visible.map(({ o, left }) => (
            <div
              key={o.code}
              className={`flex items-center gap-2 p-2.5 rounded-xl border ${left !== null && left < 0 ? 'border-rose-300 bg-rose-50' : 'border-slate-200'}`}
            >
              <div className="flex-1 min-w-0 text-xs">
                <div className="font-extrabold text-sm text-blue-800">
                  {o.vehicleCodes || '—'}
                  {o.driverNames ? (
                    <span className="ml-2 font-bold text-slate-800">· {o.driverNames}</span>
                  ) : null}
                </div>
                <div className="truncate text-slate-600">
                  {o.routeName} · {o.guests} khách ·{' '}
                  {left === null ? null : left < 0 ? (
                    <span className="text-rose-700 font-bold">⚠ quá {-left}′</span>
                  ) : (
                    <span className={left <= 5 ? 'text-amber-700 font-bold' : 'text-slate-500'}>
                      còn {left}′
                    </span>
                  )}
                </div>
                {!o.paid && (
                  <div className="mt-1 flex flex-wrap items-center gap-1">
                    <span className="font-bold text-rose-700">
                      {isRoadPay(o.paymentMethod) ? '💰 Lái xe đang giữ tiền' : '💰 Chưa thu tiền'}
                    </span>
                  </div>
                )}
              </div>
            </div>
          ))}
          <ShowMore remaining={runningMore.remaining} onMore={runningMore.more} />
        </div>
      </div>

      {data.waiting.length > 0 && (
        <div className="bg-white rounded-xl border border-amber-300 overflow-hidden">
          <div className="px-4 py-2.5 bg-amber-50 border-b border-amber-200 text-sm font-bold text-amber-900">
            ⏳ Đang chờ xe
          </div>
          <div className="p-3 space-y-2">
            {waitingMore.visible.map((o) => (
              <div key={o.code} className="p-2.5 rounded-xl border border-amber-200 bg-amber-50/50 text-xs">
                <div className="font-bold">
                  {o.code.slice(-7)} · {o.customerName} · {o.vehicles} xe
                </div>
                <div className="text-slate-600">
                  {o.driverCodes
                    ? `🔔 Đã giao ${o.driverNames || o.driverCodes}, chờ ra đón`
                    : `chờ ${minutesSince(o.createdAt, now)}′`}
                </div>
              </div>
            ))}
            <ShowMore remaining={waitingMore.remaining} onMore={waitingMore.more} />
          </div>
        </div>
      )}
    </div>
  )
}
