import { returnEta, returningMinutes } from '@/features/dispatch'
import type { TvData } from '../server'

/** Xe hôm nay, gọn: sẵn sàng / đang về / đang chạy. Dùng cho trang khách (điện thoại). */
export function CarsPanel({ data, now }: { data: TvData; now: number }) {
  const returning = data.returning
    .filter((c) => returningMinutes(c.location ?? '', now) !== null)
    .map((c) => {
      const eta = returnEta(c.location, now)
      return eta ? `${c.car} (${eta.left > 0 ? `còn ${eta.left} phút` : 'sắp tới'})` : c.car
    })
  const row = (label: string, value: string, color: string) => (
    <div className="flex items-baseline justify-between gap-3 py-2 border-b border-white/10 last:border-0">
      <span className="text-slate-200">{label}</span>
      <b className={`text-right ${color}`}>{value}</b>
    </div>
  )
  return (
    <div className="rounded-2xl bg-white/10 border border-white/15 px-4 py-2">
      {row('Xe sẵn sàng tại bến', String(data.ready), 'text-emerald-300 text-xl')}
      {row('Xe đang về bãi', returning.length ? returning.join(', ') : '—', 'text-amber-300')}
    </div>
  )
}
