import { returningMinutes } from '@/features/dispatch'
import type { TvData } from '../server'

const mins = (from: string | null, now: number) =>
  from ? Math.max(0, Math.floor((now - new Date(from).getTime()) / 60000)) : null

/** Xe hôm nay: sẵn sàng tại bến, đang về bãi, đang chạy. Dùng cho trang khách (điện thoại). */
export function CarsPanel({ data, now }: { data: TvData; now: number }) {
  const returning = data.returning
    .map((c) => ({ car: c.car, back: returningMinutes(c.location ?? '', now) }))
    .filter((c): c is { car: string; back: number } => c.back !== null)
    .sort((a, b) => b.back - a.back)
  return (
    <div className="rounded-2xl bg-white/10 border border-white/15 p-4 space-y-3">
      <h2 className="font-extrabold text-lg text-amber-300">Xe hôm nay</h2>
      <div className="flex items-center justify-between rounded-xl bg-emerald-500/15 px-3 py-2">
        <span>Xe sẵn sàng tại bến</span>
        <b className="text-2xl text-emerald-300">{data.ready}</b>
      </div>
      <div>
        <div className="text-sm font-bold text-sky-200 mb-1">🔙 Đang về bãi ({returning.length})</div>
        {returning.length === 0 ? (
          <div className="text-sm text-slate-300">Chưa có xe đang về</div>
        ) : (
          <ul className="space-y-1">
            {returning.map((c) => (
              <li key={c.car} className="flex justify-between rounded-lg bg-white/10 px-3 py-1.5 text-sm">
                <b>Xe {c.car}</b>
                <span className="text-amber-300">trả khách {c.back} phút trước</span>
              </li>
            ))}
          </ul>
        )}
      </div>
      <div>
        <div className="text-sm font-bold text-sky-200 mb-1">🚐 Đang chạy ({data.running.length})</div>
        {data.running.length === 0 ? (
          <div className="text-sm text-slate-300">Chưa có xe nào đang chạy</div>
        ) : (
          <ul className="space-y-1">
            {data.running.map((c) => {
              const m = mins(c.started_at, now)
              return (
                <li key={c.car} className="flex justify-between rounded-lg bg-white/10 px-3 py-1.5 text-sm">
                  <b>Xe {c.car}</b>
                  <span className="text-slate-200">{m === null ? 'đang chạy' : `đã chạy ${m} phút`}</span>
                </li>
              )
            })}
          </ul>
        )}
      </div>
    </div>
  )
}
