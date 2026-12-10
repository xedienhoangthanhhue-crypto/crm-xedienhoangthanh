'use client'

import { useTransition } from 'react'
import { NETWORK_ERROR } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { useToast } from '@/shared/ui/toast'
import { confirmEventAction, markCarReadyAction } from '../actions'
import { type DriverEvent, describeEvent, EVENT_LABEL, EVENT_STATUS_LABEL } from '../domain/driver'

type Props = { events: DriverEvent[]; canConfirm: boolean; canFixCar: boolean }

/** Nhật ký lái xe hôm nay: kiểm xe, đổi xe, làm thay ca, khách dọc đường. Tổ trưởng/vận hành xác nhận. */
export function EventsPanel({ events, canConfirm, canFixCar }: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  if (events.length === 0) return null

  function run(fn: () => Promise<{ ok: boolean; error?: string }>, okMsg: string) {
    start(async () => {
      try {
        const res = await fn()
        toast(res.ok ? okMsg : (res.error ?? 'Không thực hiện được'), res.ok ? 'success' : 'warning')
      } catch {
        toast(NETWORK_ERROR, 'error')
      }
    })
  }

  return (
    <div className="bg-white rounded-2xl border border-slate-200 overflow-hidden">
      <div className="px-4 py-2.5 border-b border-slate-200 bg-slate-50 text-sm font-bold text-slate-900">
        Nhật ký lái xe hôm nay ({events.length})
      </div>
      <ul className="divide-y divide-slate-100">
        {events.map((e) => {
          const pendingConfirm = e.status === 'cho_xac_nhan'
          const broken = e.kind === 'kiem_xe' && e.ok === false
          return (
            <li key={e.id} className={`p-3 text-xs flex items-start gap-2 ${broken ? 'bg-rose-50' : ''}`}>
              <div className="flex-1 min-w-0">
                <div className="font-bold text-sm text-slate-900">
                  {EVENT_LABEL[e.kind]} · {e.fullName}
                </div>
                <div className="text-slate-700">{describeEvent(e)}</div>
                <div className="text-slate-500">
                  {formatTimeDate(e.at).slice(0, 5)}
                  {e.status ? ` · ${EVENT_STATUS_LABEL[e.status] ?? e.status}` : ''}
                  {e.handledBy ? ` bởi ${e.handledBy}` : ''}
                </div>
              </div>
              {canConfirm && pendingConfirm && (
                <button
                  type="button"
                  disabled={pending}
                  onClick={() => run(() => confirmEventAction(e.id), 'Đã xác nhận')}
                  className="px-3 py-1.5 rounded-lg bg-emerald-600 text-white font-bold disabled:opacity-60"
                >
                  Xác nhận
                </button>
              )}
              {canFixCar && broken && e.carCode && (
                <button
                  type="button"
                  disabled={pending}
                  onClick={() => run(() => markCarReadyAction(e.carCode), `Xe ${e.carCode} đã sẵn sàng`)}
                  className="px-3 py-1.5 rounded-lg border border-emerald-600 text-emerald-700 font-bold disabled:opacity-60"
                >
                  Xe sửa xong
                </button>
              )}
            </li>
          )
        })}
      </ul>
    </div>
  )
}
