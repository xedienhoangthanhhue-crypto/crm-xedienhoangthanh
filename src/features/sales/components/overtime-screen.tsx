'use client'

import { formatVnd } from '@/shared/lib/format-vnd'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import type { OvertimeData } from '../domain/types'
import { OvertimeCollectPanel } from './overtime-collect-panel'

/** Màn Bù giờ riêng (chủ yêu cầu 01/01/2027): vào là thấy xe cần thu và vé đã thu, không lẫn với bán vé. */
export function OvertimeScreen({ data, canAsk }: { data: OvertimeData; canAsk: boolean }) {
  useLiveRefresh(20000, { pulse: true })
  const due = data.overtimeDue.filter((d) => !d.pendingApproval)
  const done = data.overtimeDone.filter((d) => d.todayTrip)
  const sum = (rows: readonly { amount: number }[]) => formatVnd(rows.reduce((s, r) => s + r.amount, 0))
  return (
    <div className="max-w-3xl space-y-4">
      <div className="grid grid-cols-2 gap-3">
        <div
          className={`rounded-xl border-2 p-4 ${due.length > 0 ? 'border-rose-500 bg-rose-50' : 'border-slate-200 bg-white'}`}
        >
          <div className="text-xs font-bold text-slate-600">CẦN THU</div>
          <div className={`text-2xl font-extrabold ${due.length > 0 ? 'text-rose-700' : 'text-slate-900'}`}>
            {due.length} xe
          </div>
          <div className="text-sm font-bold text-slate-700">{sum(due)}</div>
        </div>
        <div className="rounded-xl border-2 border-emerald-400 bg-emerald-50 p-4">
          <div className="text-xs font-bold text-slate-600">ĐÃ THU HÔM NAY</div>
          <div className="text-2xl font-extrabold text-emerald-800">{done.length} vé</div>
          <div className="text-sm font-bold text-slate-700">{sum(done)}</div>
        </div>
      </div>
      <OvertimeCollectPanel
        page
        due={data.overtimeDue}
        done={data.overtimeDone}
        rates={data.overtimeRates}
        requests={data.waiveRequests}
        canAsk={canAsk}
        bank={data.bank}
      />
      <p className="text-xs text-slate-500">
        Vé bù giờ của ngày trước: vào “2. Bán vé”, tìm đơn rồi bấm “In vé bù giờ”.
      </p>
    </div>
  )
}
