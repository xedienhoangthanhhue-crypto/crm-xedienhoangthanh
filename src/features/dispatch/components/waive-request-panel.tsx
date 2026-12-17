'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { requestWaiveAction } from '../actions'
import type { WaiveCandidate } from '../domain/dispatch'
import { checkWaiveReason } from '../domain/waive-reason'

/** Quầy miễn / giảm bù giờ SAU khi lái xe đã trả khách, TRƯỚC khi lái xe thu tiền khách. Số tiền do máy chủ kiểm. */
export function WaiveRequestPanel({ items, limit }: { items: WaiveCandidate[]; limit: number }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [target, setTarget] = useState<WaiveCandidate | null>(null)
  const [amount, setAmount] = useState('')
  const [reason, setReason] = useState('')
  if (items.length === 0) return null

  function close() {
    setTarget(null)
    setAmount('')
    setReason('')
  }

  function submit() {
    if (!target) return
    const value = Number(amount.replace(/\D/g, ''))
    start(async () => {
      const res = await safeAction(requestWaiveAction({ code: target.code, amount: value, reason }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(
        res.data.pendingApproval
          ? `Đã gửi xin miễn ${formatVnd(value)} — chờ điều hành / giám đốc duyệt, trong lúc chờ vẫn thu đủ ${formatVnd(target.amount)}.`
          : `Đã miễn ${formatVnd(value)}. Khách chỉ trả ${formatVnd(res.data.remaining)}.`,
        res.data.pendingApproval ? 'warning' : 'success',
      )
      close()
    })
  }

  return (
    <div className="bg-white rounded-xl p-4 border border-amber-300 shadow-xs">
      <h3 className="text-sm font-bold text-slate-900">
        ⏱️ Bù giờ chưa thu — quầy có thể miễn / giảm ({items.length})
      </h3>
      <p className="text-xs text-slate-500 mb-3">
        Chỉ làm được khi lái xe chưa thu tiền khách. Miễn tới {formatVnd(limit)} quầy tự làm (ghi lý do), trên
        mức đó chờ điều hành / giám đốc duyệt.
      </p>
      <div className="space-y-2">
        {items.map((i) => (
          <div
            key={i.code}
            className="flex flex-wrap items-center justify-between gap-2 p-3 rounded-lg border border-amber-200 bg-amber-50/60"
          >
            <div className="text-xs">
              <div className="font-bold text-imperial-800">
                {i.code} · quá {i.minutes} phút · {formatVnd(i.amount)}
              </div>
              <div className="text-slate-600">
                {i.routeName}
                {i.drivers ? ` · 🧑‍✈️ ${i.drivers}` : ''}
                {i.endedAt ? ` · về ${formatTimeDate(i.endedAt)}` : ''}
              </div>
            </div>
            <button
              type="button"
              disabled={pending}
              onClick={() => {
                setTarget(i)
                setAmount(String(i.amount))
              }}
              className="px-3 py-2 rounded-lg text-xs font-bold border-2 border-amber-500 text-amber-900 bg-white disabled:opacity-60"
            >
              Xin miễn / giảm
            </button>
          </div>
        ))}
      </div>
      <Modal
        open={target !== null}
        onClose={close}
        title={`Miễn / giảm bù giờ · ${target?.code ?? ''}`}
        size="max-w-md"
      >
        <div className="space-y-3 text-sm">
          <p>
            Bù giờ đang tính: <b>{target ? formatVnd(target.amount) : ''}</b> (quá {target?.minutes} phút).
          </p>
          <label className="block text-xs font-bold text-slate-600" htmlFor="wr-amount">
            Số tiền MIỄN (đ)
          </label>
          <input
            id="wr-amount"
            inputMode="numeric"
            value={amount}
            onChange={(e) => setAmount(e.target.value)}
            className="w-full px-3 py-2.5 rounded-lg border border-slate-300"
          />
          <label className="block text-xs font-bold text-slate-600" htmlFor="wr-reason">
            Lý do (bắt buộc)
          </label>
          <textarea
            id="wr-reason"
            rows={2}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
            placeholder="VD: khách kẹt đường, xe chờ khách chụp ảnh"
            className="w-full px-3 py-2 rounded-lg border border-slate-300"
          />
          {reason.trim() !== '' && checkWaiveReason(reason) && (
            <p className="text-xs text-rose-700">{checkWaiveReason(reason)}</p>
          )}
          <div className="flex gap-2">
            <button
              type="button"
              onClick={close}
              className="flex-1 py-3 rounded-xl border-2 border-slate-300 font-bold"
            >
              Thôi
            </button>
            <button
              type="button"
              disabled={pending || checkWaiveReason(reason) !== null || !amount}
              onClick={submit}
              className="flex-1 py-3 rounded-xl bg-amber-500 text-white font-bold disabled:opacity-50"
            >
              Gửi đề nghị miễn
            </button>
          </div>
        </div>
      </Modal>
    </div>
  )
}
