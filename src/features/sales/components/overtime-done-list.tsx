'use client'

import { formatTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import type { OvertimeDone } from '../domain/types'

export const missingInvoice = (d: OvertimeDone) => !d.invoiceNo && !d.inTicketInvoice

/** Vé bù giờ đã thu hôm nay: thấy số hóa đơn và in lại ngay (khung BÙ GIỜ và cửa sổ "Xem tất cả"). */
export function OvertimeDoneList({
  done,
  pending,
  onRetry,
  onPrint,
}: {
  done: OvertimeDone[]
  pending: boolean
  onRetry: (code: string) => void
  onPrint: (code: string) => void
}) {
  if (done.length === 0) return null
  return (
    <div>
      <div className="text-xs font-extrabold text-emerald-800 mb-1.5">
        ✅ ĐÃ THU HÔM NAY ({done.length}) · {formatVnd(done.reduce((s, d) => s + d.amount, 0))}
      </div>
      <div className="space-y-1.5">
        {done.map((d) => (
          <div
            key={d.code}
            className="flex items-center gap-2 p-2 rounded-lg bg-white border border-emerald-300 text-xs"
          >
            <span className="flex-1 min-w-0">
              <span className="block text-slate-900">
                Xe <b>{d.cars || '—'}</b> · <b>{formatVnd(d.amount)}</b>
              </span>
              <span className="block text-slate-500">
                {d.code} · thu lúc {formatTime(d.at)}
              </span>
              {missingInvoice(d) ? (
                <span className="block font-bold text-rose-700">⚠️ CHƯA CÓ HÓA ĐƠN</span>
              ) : (
                <span className="block text-slate-500">
                  {d.invoiceNo ? `Hóa đơn ${d.invoiceNo}` : 'Đã gồm trong hóa đơn vé'}
                </span>
              )}
            </span>
            {missingInvoice(d) && d.canInvoice && (
              <button
                type="button"
                disabled={pending}
                onClick={() => onRetry(d.code)}
                className="px-2.5 py-1.5 rounded-lg bg-rose-600 text-white font-bold disabled:opacity-60"
              >
                Xuất hóa đơn
              </button>
            )}
            <button
              type="button"
              onClick={() => onPrint(d.code)}
              className="px-3 py-2 rounded-lg bg-emerald-700 text-white font-bold whitespace-nowrap"
            >
              🖨️ In lại
            </button>
          </div>
        ))}
      </div>
    </div>
  )
}
