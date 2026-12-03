'use client'

import { ArrowDown, ArrowUp } from 'lucide-react'
import { useTransition } from 'react'
import { useToast } from '@/shared/ui/toast'
import { passAction, reorderAction } from '../actions'
import { type DriverRow, isLate, queueOf, STATE_LABEL } from '../domain/driver'

type Props = { rows: DriverRow[]; nowMs: number; canReorder: boolean; canPassOther: boolean; myCode: string }

/** Bảng hàng lượt cho tổ trưởng / quầy / điều hành: đẩy lên-xuống, chuyển lượt người vắng. */
export function SupervisorBoard({ rows, nowMs, canReorder, canPassOther, myCode }: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const queue = queueOf(rows)
  const others = rows.filter((r) => r.state !== 'cho')

  function run(fn: () => Promise<{ ok: boolean; error?: string }>, okMsg: string) {
    start(async () => {
      const res = await fn()
      toast(res.ok ? okMsg : (res.error ?? 'Không thực hiện được'), res.ok ? 'success' : 'warning')
    })
  }

  return (
    <div className="bg-white rounded-2xl border border-slate-200 overflow-hidden">
      <div className="px-4 py-2.5 border-b border-slate-200 bg-slate-50 text-sm font-bold text-slate-900">
        Hàng lượt hôm nay · {queue.length} chờ · {rows.length} lái xe vào ca
      </div>
      <ol className="divide-y divide-slate-100">
        {queue.length === 0 && <li className="p-3 text-center text-xs text-slate-500">Hàng đang trống.</li>}
        {queue.map((r, i) => (
          <li key={r.staffCode} className="flex items-center gap-2 px-3 py-2 text-sm">
            <span className="w-6 text-slate-500">{i + 1}</span>
            <div className="flex-1 min-w-0">
              <div className="font-bold leading-tight">{r.fullName}</div>
              <div className="text-xs text-slate-600">
                Xe {r.carCode} · {r.trips} chuyến{r.team ? ` · ${r.team}` : ''}
              </div>
            </div>
            {canReorder && (
              <>
                <button
                  type="button"
                  aria-label={`Đẩy ${r.fullName} lên`}
                  disabled={pending || i === 0}
                  onClick={() =>
                    run(() => reorderAction({ staff: r.staffCode, dir: 'up' }), 'Đã đẩy lên 1 bậc')
                  }
                  className="p-2 rounded-lg border border-slate-300 disabled:opacity-40"
                >
                  <ArrowUp size={16} />
                </button>
                <button
                  type="button"
                  aria-label={`Đẩy ${r.fullName} xuống`}
                  disabled={pending || i === queue.length - 1}
                  onClick={() =>
                    run(() => reorderAction({ staff: r.staffCode, dir: 'down' }), 'Đã đẩy xuống 1 bậc')
                  }
                  className="p-2 rounded-lg border border-slate-300 disabled:opacity-40"
                >
                  <ArrowDown size={16} />
                </button>
              </>
            )}
          </li>
        ))}
      </ol>
      {others.length > 0 && (
        <div className="border-t border-slate-200">
          <div className="px-4 py-2 bg-slate-50 text-xs font-bold text-slate-600">
            Đang chạy / nghỉ / tới lượt
          </div>
          <ul className="divide-y divide-slate-100">
            {others.map((r) => {
              const late = isLate(r, nowMs)
              return (
                <li
                  key={r.staffCode}
                  className={`flex items-center gap-2 px-3 py-2 text-sm ${late ? 'bg-yellow-100' : ''}`}
                >
                  <div className="flex-1 min-w-0">
                    <div className="font-bold leading-tight">{r.fullName}</div>
                    <div className="text-xs text-slate-600">
                      {STATE_LABEL[r.state]}
                      {r.carCode ? ` · Xe ${r.carCode}` : ''} · {r.trips} chuyến
                      {late ? ' · ⚠️ chưa đón quá 3 phút' : ''}
                    </div>
                  </div>
                  {canPassOther && r.state === 'toi_luot' && r.staffCode !== myCode && (
                    <button
                      type="button"
                      disabled={pending}
                      onClick={() => run(() => passAction(r.staffCode), 'Đã chuyển lượt cho người kế tiếp')}
                      className="px-3 py-1.5 rounded-lg bg-amber-500 text-white text-xs font-bold disabled:opacity-60"
                    >
                      Chuyển lượt
                    </button>
                  )}
                </li>
              )
            })}
          </ul>
        </div>
      )}
    </div>
  )
}
