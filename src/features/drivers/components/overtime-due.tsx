'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import { collectOvertimeAction } from '../actions'
import type { OvertimeDue } from '../domain/driver'

/** Tiền bù giờ lái xe phải thu của khách. Số do máy chủ tính; lái xe chỉ ghi khách trả bằng gì. */
export function OvertimeDuePanel({ due }: { due: OvertimeDue }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [showQr, setShowQr] = useState<string | null>(null)
  if (due.rows.length === 0) return null

  const collect = (code: string, method: 'Tiền mặt' | 'Chuyển khoản QR') =>
    start(async () => {
      const res = await safeAction(collectOvertimeAction({ code, method }))
      toast(
        res.ok
          ? method === 'Tiền mặt'
            ? 'Đã ghi thu. Nhớ nộp tiền cho kế toán.'
            : 'Đã ghi khách chuyển khoản.'
          : res.error,
        res.ok ? 'success' : 'error',
      )
    })

  return (
    <div className="space-y-3">
      {due.rows.map((r) => (
        <div key={r.code} className="rounded-2xl border-2 border-rose-500 bg-rose-50 p-4 space-y-2">
          <div className="text-sm font-bold text-rose-800">⏱️ THU TIỀN BÙ GIỜ CỦA KHÁCH</div>
          <div className="text-4xl font-extrabold text-rose-700">{formatVnd(r.amount)}</div>
          <div className="text-sm text-slate-700">
            {r.routeName} · quá {r.minutes} phút · đơn {r.code}
          </div>
          {r.pendingApproval ? (
            <p className="text-sm font-semibold text-amber-800">Đang chờ điều hành duyệt miễn, chưa thu.</p>
          ) : (
            <>
              {showQr === r.code && due.bank && (
                // biome-ignore lint/performance/noImgElement: ảnh QR chuyển khoản của VietQR
                <img
                  alt="Mã QR chuyển khoản cho công ty"
                  className="mx-auto w-64 bg-white rounded-xl"
                  src={`https://img.vietqr.io/image/${encodeURIComponent(due.bank.code)}-${encodeURIComponent(due.bank.account)}-compact2.png?amount=${r.amount}&addInfo=${encodeURIComponent(`${r.code} tien bu gio`)}&accountName=${encodeURIComponent(due.bank.name)}`}
                />
              )}
              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  disabled={pending}
                  onClick={() => collect(r.code, 'Tiền mặt')}
                  className="py-3 rounded-xl bg-emerald-600 text-white font-extrabold disabled:opacity-60"
                >
                  💵 Đã thu tiền mặt
                </button>
                {due.bank && showQr !== r.code ? (
                  <button
                    type="button"
                    onClick={() => setShowQr(r.code)}
                    className="py-3 rounded-xl border-2 border-blue-600 bg-white text-blue-700 font-extrabold"
                  >
                    🏦 Khách chuyển khoản
                  </button>
                ) : (
                  <button
                    type="button"
                    disabled={pending || !due.bank}
                    onClick={() => collect(r.code, 'Chuyển khoản QR')}
                    className="py-3 rounded-xl bg-blue-600 text-white font-extrabold disabled:opacity-60"
                  >
                    ✓ Khách đã chuyển
                  </button>
                )}
              </div>
            </>
          )}
        </div>
      ))}
    </div>
  )
}
