'use client'

import { useEffect, useState } from 'react'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { type ActiveOrder, hhmmVn, type TripPreview } from '../domain/dispatch'

type Props = {
  order: ActiveOrder | null
  preview: TripPreview | null
  pending: boolean
  onClose: () => void
  /** `overtime` undefined = thu đủ theo máy chủ. */
  onConfirm: (overtime: number | undefined, reason: string) => void
}

const digits = (s: string) => Number.parseInt(s.replace(/\D/g, ''), 10) || 0
const dot = (n: number) => new Intl.NumberFormat('vi-VN').format(n)

/** Hộp "Khách đi quá giờ": số liệu và trần do MÁY CHỦ tính; quầy chỉ giảm/miễn (có lý do) — AGENTS 17. */
export function CompleteTripDialog({ order, preview, pending, onClose, onConfirm }: Props) {
  const [amount, setAmount] = useState('')
  const [reason, setReason] = useState('')

  useEffect(() => {
    if (preview) setAmount(dot(preview.maxAmount)) // mặc định hiện sẵn số máy chủ tính; muốn giảm thì chọn "Không thu"
    setReason(preview?.odd ? `${preview.warn} — quên bấm Hoàn tất` : '')
  }, [preview])

  const open = Boolean(order && preview)
  const max = preview?.maxAmount ?? 0
  const chosen = Math.min(digits(amount), max)
  const reduced = chosen < max
  const waived = max - chosen
  const limit = preview?.waiveLimit ?? 0
  const selfOk = Boolean(preview?.canWaive || (preview?.odd && chosen === 0))
  const needApproval = reduced && !selfOk && waived > limit
  const allowed = true
  const needReason = reduced && reason.trim().length < 3
  const warn = preview?.warn ?? ''

  return (
    <Modal open={open} onClose={onClose} title={`Hoàn tất chuyến · ${order?.code ?? ''}`} size="max-w-md">
      {order && preview && (
        <div className="space-y-4 text-sm">
          <div className={`rounded-xl p-3 text-white ${preview.odd ? 'bg-rose-600' : 'bg-amber-500'}`}>
            <div className="text-lg font-extrabold">⏱ Khách đi quá giờ {dot(preview.overtimeMin)} phút</div>
          </div>
          <div className="grid grid-cols-3 gap-2 text-center">
            <div className="rounded-xl bg-slate-50 border border-slate-200 p-2">
              <div className="text-[11px] text-slate-500">Gói</div>
              <div className="font-extrabold text-slate-900">{preview.planned ?? '—'} phút</div>
            </div>
            <div className="rounded-xl bg-slate-50 border border-slate-200 p-2">
              <div className="text-[11px] text-slate-500">Đã đi</div>
              <div className="font-extrabold text-slate-900">{dot(preview.used)} phút</div>
            </div>
            <div className="rounded-xl bg-amber-50 border border-amber-200 p-2">
              <div className="text-[11px] text-slate-500">Quá</div>
              <div className="font-extrabold text-amber-700">+{dot(preview.overtimeMin)} phút</div>
            </div>
          </div>
          <div className="text-xs font-semibold text-slate-700">
            {preview.dropoffAt
              ? `📷 Tính đến giờ lái xe gửi ảnh trả khách (${hhmmVn(Date.parse(preview.dropoffAt))}) — bấm XE VỀ trễ không làm giảm tiền.`
              : 'Chưa có ảnh trả khách của lái xe — tính đến bây giờ.'}{' '}
            {preview.allowanceMin > 0
              ? `Trừ ${preview.allowanceMin} phút khách xuống xe, chào hỏi → tính tiền ${dot(preview.countedMin)} phút${preview.graceMin > 0 ? ` (chỉ thu khi trên ${preview.graceMin} phút)` : ''}.`
              : `Du di ${preview.graceMin} phút khách xuống xe, chào hỏi: quá trên ${preview.graceMin} phút thì thu đủ ${dot(preview.countedMin)} phút.`}
          </div>
          <div className="text-xs text-slate-600">
            🛺 Xe <b>{order.cars || '—'}</b>
            {order.drivers ? ` · ${order.drivers}` : ''} · {order.routeName} · {order.guests} khách
          </div>
          {warn && (
            <div className="p-3 rounded-xl bg-rose-50 border border-rose-200 text-rose-800 text-xs font-semibold">
              ⚠ {warn} — có thể đã quên bấm "Hoàn tất". Nếu đúng vậy, bấm "Không thu (0đ)".
            </div>
          )}
          <div>
            <label htmlFor="ot-amount" className="block text-xs font-bold text-slate-700 mb-1">
              Tiền bù giờ thu thêm
            </label>
            <div className="flex items-center rounded-xl border-2 border-slate-300 focus-within:border-imperial-600 overflow-hidden">
              <input
                id="ot-amount"
                inputMode="numeric"
                value={amount}
                onFocus={(e) => e.currentTarget.select()}
                onChange={(e) => setAmount(dot(Math.min(digits(e.target.value), max)))}
                className="flex-1 px-4 py-3 text-2xl font-extrabold text-slate-900 outline-none"
              />
              <span className="px-4 text-slate-500 font-bold">đ</span>
            </div>
            <div className="text-[11px] text-slate-500 mt-1">
              Máy chủ tính: {preview.perMin ? `${dot(preview.perMin)} đ/phút` : ''}
              {preview.vehicles > 1 ? ` × ${preview.vehicles} xe` : ''}, làm tròn lên nghìn. Tối đa{' '}
              {formatVnd(max)}.
            </div>
            <div className="flex gap-2 mt-2">
              <button
                type="button"
                onClick={() => setAmount(dot(max))}
                className="flex-1 py-2 rounded-lg border border-amber-300 bg-amber-50 text-amber-900 text-xs font-bold"
              >
                Thu đủ {formatVnd(max)}
              </button>
              <button
                type="button"
                onClick={() => setAmount('0')}
                className="flex-1 py-2 rounded-lg border border-slate-300 bg-white text-slate-700 text-xs font-bold"
              >
                Không thu (0đ)
              </button>
            </div>
          </div>
          {reduced && (
            <div>
              <label htmlFor="ot-reason" className="block text-xs font-bold text-slate-700 mb-1">
                Lý do giảm / miễn
              </label>
              <input
                id="ot-reason"
                value={reason}
                maxLength={300}
                onChange={(e) => setReason(e.target.value)}
                className="w-full px-3 py-2 rounded-xl border border-slate-300 text-sm"
                placeholder="VD: xe hỏng giữa đường, khách đợi lâu"
              />
              {needApproval && (
                <p className="text-[11px] text-amber-800 font-semibold mt-1">
                  Quầy chỉ tự miễn tối đa {formatVnd(limit)}/chuyến. Miễn {formatVnd(waived)} cần điều hành /
                  giám đốc duyệt — trong lúc chờ vẫn thu đủ {formatVnd(max)}.
                </p>
              )}
            </div>
          )}
          <div className="flex gap-2">
            <button
              type="button"
              onClick={onClose}
              className="flex-1 py-3 rounded-xl border border-slate-300 bg-white font-bold text-slate-700"
            >
              Hủy
            </button>
            <button
              type="button"
              disabled={pending || !allowed || needReason}
              onClick={() => onConfirm(chosen, reason.trim())}
              className="flex-[2] py-3 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white font-extrabold disabled:opacity-50"
            >
              {needApproval ? '✓ Hoàn tất & gửi xin duyệt miễn' : '✓ Hoàn tất chuyến'}
            </button>
          </div>
        </div>
      )}
    </Modal>
  )
}
