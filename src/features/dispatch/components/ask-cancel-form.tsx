'use client'

import { useState } from 'react'
import { formatVnd } from '@/shared/lib/format-vnd'
import { checkWaiveReason, FORCE_MAJEURE, WAIVE_APPROVER } from '../domain/waive-reason'

/** Quầy nhắn xin hủy bù giờ khi bất khả kháng: chỉ chọn / ghi lý do, số tiền do máy chủ lấy. */
export function AskCancelForm({
  target,
  pending,
  error,
  onSend,
  onBack,
  backLabel = 'Quay lại thu tiền',
}: {
  target: { cars: string; minutes: number; amount: number }
  pending: boolean
  error: string
  onSend: (reason: string) => void
  onBack: () => void
  backLabel?: string
}) {
  const [reason, setReason] = useState('')
  const wrong = checkWaiveReason(reason)
  return (
    <div className="space-y-3 text-sm">
      <div className="text-center text-slate-600">
        Xe {target.cars || '—'} · trễ {target.minutes} phút ·{' '}
        <b className="text-slate-900">{formatVnd(target.amount)}</b>
      </div>
      <p className="p-3 rounded-lg bg-amber-50 border border-amber-300 text-xs text-amber-900">
        Chỉ dùng khi bất khả kháng. Tiền chưa hủy ngay, phải chờ {WAIVE_APPROVER} đồng ý.
      </p>
      <div className="grid grid-cols-2 gap-2">
        {FORCE_MAJEURE.map((r) => (
          <button
            key={r}
            type="button"
            aria-pressed={reason === r}
            onClick={() => setReason(r)}
            className={`min-h-11 px-2 rounded-lg border-2 text-xs font-bold ${reason === r ? 'border-imperial-700 bg-purple-50 text-imperial-800' : 'border-slate-200 text-slate-700'}`}
          >
            {r}
          </button>
        ))}
      </div>
      <label className="block text-xs font-semibold text-slate-600">
        Lý do (bắt buộc)
        <textarea
          value={reason}
          onChange={(e) => setReason(e.target.value)}
          rows={3}
          maxLength={300}
          placeholder="VD: mưa ngập đường Đặng Thái Thân, xe phải quay đầu"
          className="mt-1 w-full px-3 py-2.5 rounded-lg border border-slate-300 bg-white text-base font-normal text-slate-900"
        />
      </label>
      {reason.trim() !== '' && wrong && <p className="text-xs text-rose-700">{wrong}</p>}
      {error && (
        <p role="alert" className="p-3 rounded-lg bg-rose-50 text-rose-700 text-sm font-bold">
          ⚠️ {error}
        </p>
      )}
      <button
        type="button"
        disabled={pending || wrong !== null}
        onClick={() => onSend(reason.trim())}
        className="w-full py-4 rounded-xl bg-amber-500 text-white text-base font-extrabold disabled:opacity-50"
      >
        {pending ? 'ĐANG GỬI…' : `📨 GỬI ${WAIVE_APPROVER.toUpperCase()} DUYỆT`}
      </button>
      <button
        type="button"
        disabled={pending}
        onClick={onBack}
        className="w-full py-2 text-xs font-bold text-slate-600 underline"
      >
        {backLabel}
      </button>
    </div>
  )
}
