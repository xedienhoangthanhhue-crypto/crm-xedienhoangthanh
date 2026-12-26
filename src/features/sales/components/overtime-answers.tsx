import type { WaiveRequest } from '@/features/dispatch'
import { formatVnd } from '@/shared/lib/format-vnd'

/** Câu trả lời hôm nay: quầy biết xe nào đã được hủy, xe nào phải thu đủ. */
export function OvertimeAnswers({ requests }: { requests: WaiveRequest[] }) {
  const answered = requests.filter((r) => r.status !== 'cho_duyet')
  if (answered.length === 0) return null
  return (
    <div>
      <div className="text-xs font-bold text-slate-500 mb-1.5">ĐÃ XIN HỦY HÔM NAY ({answered.length})</div>
      <div className="space-y-1.5">
        {answered.map((r) => (
          <div
            key={r.code}
            className="p-2 rounded-lg border border-slate-200 bg-white text-xs text-slate-600"
          >
            <div className="flex justify-between gap-2">
              <span className="text-slate-900">
                Xe {r.cars || '—'} · <b>{formatVnd(r.amount)}</b>
              </span>
              <b className={r.status === 'da_duyet' ? 'text-emerald-700' : 'text-rose-700'}>
                {r.status === 'da_duyet' ? '✅ Đã hủy, không thu' : '✕ Không đồng ý, thu đủ'}
              </b>
            </div>
            <div>
              {r.decidedBy || 'Điều hành'} trả lời{r.note ? `: ${r.note}` : ''}
            </div>
          </div>
        ))}
      </div>
    </div>
  )
}
