'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import { receiveOvertimeAction } from '../actions'
import { COUNTERS, type OvertimeRow } from '../domain/finance'

const btn = 'px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient disabled:opacity-60'

/** Tiền bù giờ chưa thu (mọi ngày, không chỉ ngày đang xem). Quầy thường thu ở màn Bán nhanh. */
export function OvertimePending({ rows, canReceive }: { rows: OvertimeRow[]; canReceive: boolean }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [counter, setCounter] = useState('')
  if (rows.length === 0) return null

  const receive = (code: string, method?: 'Tiền mặt' | 'Chuyển khoản QR') =>
    start(async () => {
      const res = await safeAction(
        receiveOvertimeAction({ code, ...(method ? { method } : {}), ...(counter ? { counter } : {}) }),
      )
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      const inv = res.data.invoice
      toast(
        inv.status === 'da_phat_hanh'
          ? `Đã nhận tiền bù giờ đơn ${code}, hóa đơn số ${inv.invoiceNo}`
          : `Đã nhận tiền bù giờ đơn ${code}`,
        'success',
      )
      if (inv.status === 'loi' || inv.status === 'cho')
        toast(`Hóa đơn bù giờ chưa xuất được: ${inv.message ?? 'kế toán xuất sau'}`, 'warning')
    })

  return (
    <section className="bg-white rounded-xl border-2 border-amber-300 shadow-xs">
      <div className="p-4 border-b border-slate-100">
        <h4 className="text-sm font-bold">
          Tiền bù giờ chưa thu ({rows.length} khoản · {formatVnd(rows.reduce((s, r) => s + r.amount, 0))})
        </h4>
        <p className="text-xs text-slate-500">
          Nhận đủ tiền mặt, hoặc thấy tiền về tài khoản, rồi mới bấm xác nhận.
        </p>
        {canReceive && (
          <label className="mt-2 flex items-center gap-2 text-xs font-semibold text-slate-700">
            Tiền bỏ vào ngăn kéo của
            <select
              value={counter}
              onChange={(e) => setCounter(e.target.value)}
              className="px-2 py-1.5 rounded-lg border border-slate-300 bg-white"
            >
              <option value="">Kế toán giữ (không tính vào quầy nào)</option>
              {COUNTERS.map((c) => (
                <option key={c} value={c}>
                  {c}
                </option>
              ))}
            </select>
          </label>
        )}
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
                <td className="p-2 text-right whitespace-nowrap space-x-1">
                  {canReceive && !r.pendingApproval ? (
                    r.method ? (
                      <button
                        type="button"
                        className={btn}
                        disabled={pending}
                        onClick={() => receive(r.code)}
                      >
                        Đã nhận
                      </button>
                    ) : (
                      <>
                        <button
                          type="button"
                          className={btn}
                          disabled={pending}
                          onClick={() => receive(r.code, 'Tiền mặt')}
                        >
                          Đã nhận tiền mặt
                        </button>
                        <button
                          type="button"
                          className={btn}
                          disabled={pending}
                          onClick={() => receive(r.code, 'Chuyển khoản QR')}
                        >
                          Đã nhận CK
                        </button>
                      </>
                    )
                  ) : null}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  )
}
