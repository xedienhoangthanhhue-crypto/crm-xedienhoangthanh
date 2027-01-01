'use client'

import { useRef, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { receiveOvertimeAction } from '../actions'
import { COUNTERS, type OvertimeRow } from '../domain/finance'

type Method = 'Tiền mặt' | 'Chuyển khoản QR'
const btn = 'px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient disabled:opacity-60'

/**
 * Tiền bù giờ chưa thu (mọi ngày, không chỉ ngày đang xem). Quầy thường thu ở mục Bù giờ.
 * Bấm Thu chỉ mở hộp hỏi lại: ghi thu xong là ra hóa đơn thuế ngay, không để một lần chạm nhầm
 * sinh hóa đơn (chủ báo 01/01/2027, vé 0054).
 */
export function OvertimePending({ rows, canReceive }: { rows: OvertimeRow[]; canReceive: boolean }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [counter, setCounter] = useState('')
  const [method, setMethod] = useState<Method | null>(null)
  const [target, setTarget] = useState<OvertimeRow | null>(null)
  const [error, setError] = useState('')
  const busy = useRef(false)
  if (rows.length === 0 && target === null) return null

  function ask(r: OvertimeRow) {
    setMethod(null)
    setCounter('')
    setError('')
    setTarget(r)
  }

  function receive() {
    if (!target || busy.current || !(target.method || method)) return
    busy.current = true
    setError('')
    const code = target.code
    start(async () => {
      try {
        const res = await safeAction(
          receiveOvertimeAction({
            code,
            ...(!target.method && method ? { method } : {}),
            ...(counter ? { counter } : {}),
          }),
        )
        if (!res.ok) {
          setError(res.error)
          return
        }
        setTarget(null)
        const inv = res.data.invoice
        toast(
          inv.status === 'da_phat_hanh'
            ? `Đã nhận tiền bù giờ đơn ${code}, hóa đơn số ${inv.invoiceNo}`
            : `Đã nhận tiền bù giờ đơn ${code}`,
          'success',
        )
        if (inv.status === 'loi' || inv.status === 'cho')
          toast(`Hóa đơn bù giờ chưa xuất được: ${inv.message ?? 'kế toán xuất sau'}`, 'warning')
      } finally {
        busy.current = false
      }
    })
  }

  return (
    <section className="bg-white rounded-xl border-2 border-amber-300 shadow-xs">
      <div className="p-4 border-b border-slate-100">
        <h4 className="text-sm font-bold">
          Tiền bù giờ chưa thu ({rows.length} khoản · {formatVnd(rows.reduce((s, r) => s + r.amount, 0))})
        </h4>
        <p className="text-xs text-slate-500">
          Đây là tiền CHƯA thu, không phải đối soát. Bấm Thu là ra thêm một hóa đơn thuế.
        </p>
      </div>
      <div className="overflow-x-auto">
        <table className="w-full text-xs">
          <tbody>
            {rows.map((r) => (
              <tr key={r.code} className="border-t border-slate-100">
                <td className="p-2 whitespace-nowrap">{formatDateTime(r.endedAt)}</td>
                <td className="p-2 font-mono">{r.code}</td>
                <td className="p-2">
                  {r.drivers || '—'}
                  <span className="block text-slate-500">quá {r.minutes} phút</span>
                </td>
                <td className="p-2 text-right font-bold">{formatVnd(r.amount)}</td>
                <td className="p-2">
                  {r.pendingApproval ? (
                    <span className="text-amber-700">Chờ duyệt miễn</span>
                  ) : r.method ? (
                    <span className="text-emerald-700">
                      Lái xe đã thu ({r.method === 'Tiền mặt' ? 'tiền mặt' : 'khách chuyển khoản'})
                    </span>
                  ) : (
                    <span className="text-rose-700 font-semibold">Chưa thu</span>
                  )}
                </td>
                <td className="p-2 text-right whitespace-nowrap">
                  {canReceive && !r.pendingApproval && (
                    <button type="button" className={btn} disabled={pending} onClick={() => ask(r)}>
                      Thu tiền…
                    </button>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <Modal open={target !== null} onClose={() => setTarget(null)} title="Thu tiền bù giờ?">
        {target && (
          <div className="space-y-3 text-sm">
            <div className="text-center">
              <div className="text-xs text-slate-600">
                {target.code}
                {target.drivers ? ` · ${target.drivers}` : ''} · quá {target.minutes} phút
              </div>
              <div className="text-4xl font-extrabold text-slate-900 my-1">{formatVnd(target.amount)}</div>
            </div>
            <p className="p-3 rounded-lg bg-rose-50 text-rose-800 text-xs font-bold">
              ⚠️ Bấm xong là ra hóa đơn thuế ngay, không xóa được. Đã xuất tay bên Viettel rồi thì ĐỪNG bấm,
              báo kế toán.
            </p>
            {!target.method && (
              <div className="grid grid-cols-2 gap-2">
                {(['Tiền mặt', 'Chuyển khoản QR'] as const).map((m) => (
                  <button
                    key={m}
                    type="button"
                    aria-pressed={method === m}
                    onClick={() => setMethod(m)}
                    className={`py-3 rounded-xl border-2 font-bold ${method === m ? 'border-imperial-700 bg-purple-50 text-imperial-800' : 'border-slate-200 text-slate-600'}`}
                  >
                    {m === 'Tiền mặt' ? '💵 Tiền mặt' : '🏦 Chuyển khoản'}
                  </button>
                ))}
              </div>
            )}
            <label className="block text-xs font-semibold text-slate-700">
              Tiền bỏ vào ngăn kéo của
              <select
                value={counter}
                onChange={(e) => setCounter(e.target.value)}
                className="mt-1 w-full px-2 py-2.5 rounded-lg border border-slate-300 bg-white"
              >
                <option value="">Kế toán giữ (không tính vào quầy nào)</option>
                {COUNTERS.map((c) => (
                  <option key={c} value={c}>
                    {c}
                  </option>
                ))}
              </select>
            </label>
            {error && (
              <p role="alert" className="p-3 rounded-lg bg-rose-50 text-rose-700 font-bold">
                ⚠️ {error}
              </p>
            )}
            <button
              type="button"
              disabled={pending || !(target.method || method)}
              onClick={receive}
              className="w-full py-3.5 rounded-xl bg-emerald-600 text-white font-extrabold disabled:opacity-50"
            >
              {pending
                ? 'ĐANG LƯU…'
                : target.method || method
                  ? '✅ ĐÃ NHẬN TIỀN, XUẤT HÓA ĐƠN'
                  : 'Chọn cách khách trả trước'}
            </button>
            <button
              type="button"
              disabled={pending}
              onClick={() => setTarget(null)}
              className="w-full min-h-11 rounded-xl border-2 border-slate-300 font-bold text-slate-700"
            >
              Chưa thu, quay lại
            </button>
          </div>
        )}
      </Modal>
    </section>
  )
}
