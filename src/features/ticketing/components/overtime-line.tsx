'use client'

import { formatVnd } from '@/shared/lib/format-vnd'
import type { OrderOvertime } from '../domain/ticketing'

/** Khung bù giờ của một đơn: đã thu thì in lại vé bù giờ bất kỳ ngày nào, chưa thu thì chỉ chỗ thu. */
export function OvertimeLine({ code, overtime: ot }: { code: string; overtime: OrderOvertime }) {
  return (
    <div
      className={`mt-2 flex flex-wrap items-center gap-2 rounded-lg border p-2 ${ot.collected ? 'border-emerald-400 bg-emerald-50' : 'border-rose-400 bg-rose-50'}`}
    >
      <span className="flex-1 min-w-48 text-slate-900">
        ⏱️ <b>Bù giờ {formatVnd(ot.amount)}</b> · trễ {ot.minutes} phút ·{' '}
        {ot.collected ? (
          <>
            <b className="text-emerald-800">ĐÃ THU</b>
            {ot.method ? ` ${ot.method.toLowerCase()}` : ''}
            {ot.invoiceNo ? ` · Hóa đơn ${ot.invoiceNo}` : ''}
          </>
        ) : (
          <b className="text-rose-700">CHƯA THU</b>
        )}
      </span>
      {ot.collected && (
        <button
          type="button"
          onClick={() => window.open(`/in/ve/${encodeURIComponent(code)}?mode=bugio&print=1`, '_blank')}
          className="px-4 py-2 rounded-lg bg-emerald-700 text-white font-bold"
        >
          🖨️ In vé bù giờ
        </button>
      )}
    </div>
  )
}
