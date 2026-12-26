import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import type { WaivePending, WaiveRequest } from '../domain/dispatch'
import { WaivePendingPanel } from './waive-pending'

/** Màn "Yêu cầu nhân viên": yêu cầu đang chờ trả lời ở trên, 7 ngày đã trả lời ở dưới. */
export function StaffRequests({ pending, answered }: { pending: WaivePending[]; answered: WaiveRequest[] }) {
  return (
    <div className="space-y-6">
      {pending.length > 0 ? (
        <WaivePendingPanel rows={pending} />
      ) : (
        <div className="bg-white rounded-xl p-6 border border-slate-200 shadow-xs text-center">
          <p className="text-sm font-bold text-emerald-700">✅ Không có yêu cầu nào đang chờ</p>
          <p className="mt-1 text-xs text-slate-500">
            Quầy gửi yêu cầu mới thì nút đỏ hiện ở góc trên màn hình, không cần tải lại trang.
          </p>
        </div>
      )}
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
        <h3 className="mb-3 text-sm font-bold text-slate-900">Đã trả lời trong 7 ngày ({answered.length})</h3>
        {answered.length === 0 && <p className="text-xs text-slate-500">Chưa có yêu cầu nào.</p>}
        <div className="space-y-2">
          {answered.map((r) => {
            const yes = r.status === 'da_duyet'
            return (
              <div key={r.code} className="p-3 rounded-lg border border-slate-200 text-xs text-slate-600">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-sm font-bold text-slate-900">
                    Xe {r.cars || '—'} · trễ {r.minutes} phút · {formatVnd(r.amount)}
                  </span>
                  <span
                    className={`px-2 py-0.5 rounded-full font-bold ${yes ? 'bg-emerald-100 text-emerald-800' : 'bg-rose-100 text-rose-800'}`}
                  >
                    {yes ? 'Đã hủy' : 'Không đồng ý'}
                  </span>
                </div>
                <div className="mt-1">
                  Lý do: <span className="text-slate-900">{r.reason || 'không ghi'}</span>
                </div>
                {!yes && r.note && (
                  <div>
                    Trả lời: <span className="text-slate-900">{r.note}</span>
                  </div>
                )}
                <div>
                  {r.code} · người xin: {r.by || '—'} · người trả lời: {r.decidedBy || '—'}
                  {r.decidedAt ? ` lúc ${formatTimeDate(r.decidedAt)}` : ''}
                </div>
              </div>
            )
          })}
        </div>
      </div>
    </div>
  )
}
