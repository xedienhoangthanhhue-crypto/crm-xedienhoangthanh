'use client'

import { useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import { roadCashReceivedAction } from '../actions'
import type { RoadCash } from '../domain/dispatch'

/** "Lái xe đã nộp": khách dọc đường lái xe thu tiền mặt, quầy bấm khi đã nhận đủ tiền. */
export function RoadCashPanel({ items, canReceive }: { items: RoadCash[]; canReceive: boolean }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  if (items.length === 0) return null
  const total = items.reduce((s, i) => s + i.amount, 0)

  function receive(code: string) {
    start(async () => {
      const res = await safeAction(roadCashReceivedAction(code))
      toast(res.ok ? `Đã nhận tiền đơn ${code}` : res.error, res.ok ? 'success' : 'error')
    })
  }

  return (
    <div className="bg-white rounded-xl p-4 border border-amber-300 shadow-xs">
      <h3 className="text-sm font-bold text-slate-900">
        💵 Khách dọc đường — lái xe thu, quầy chưa nhận ({items.length} đơn · {formatVnd(total)})
      </h3>
      <p className="text-xs text-slate-500 mb-3">Lái xe nộp tiền mặt tại quầy thì bấm "Đã nhận tiền".</p>
      <div className="space-y-2">
        {items.map((i) => (
          <div
            key={i.code}
            className="flex flex-wrap items-center justify-between gap-2 p-3 rounded-lg border border-amber-200 bg-amber-50/60"
          >
            <div className="text-xs">
              <div className="font-bold text-imperial-800">
                {i.code} · {formatVnd(i.amount)}
              </div>
              <div className="text-slate-600">
                {i.routeName} · {i.guests} khách{i.driver ? ` · 🧑‍✈️ ${i.driver}` : ''} ·{' '}
                {formatTimeDate(i.createdAt)}
              </div>
            </div>
            {canReceive && (
              <button
                type="button"
                disabled={pending}
                onClick={() => receive(i.code)}
                className="px-3 py-2 rounded-lg text-xs font-bold bg-emerald-600 text-white disabled:opacity-60"
              >
                ✓ Đã nhận tiền
              </button>
            )}
          </div>
        ))}
      </div>
    </div>
  )
}
