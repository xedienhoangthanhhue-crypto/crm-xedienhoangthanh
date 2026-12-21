import type { OvertimeDue } from '../domain/driver'

/** Báo lái xe chuyến đã trễ giờ và trễ bao nhiêu phút. KHÔNG hiện tiền: quầy vé thu bù giờ (chủ chốt 21/12/2026). */
export function OvertimeDuePanel({ due }: { due: OvertimeDue }) {
  if (due.rows.length === 0) return null
  return (
    <div className="space-y-3">
      {due.rows.map((r) => (
        <div key={r.code} className="rounded-2xl border-2 border-rose-500 bg-rose-50 p-4 space-y-1">
          <div className="text-sm font-bold text-rose-800">⏱️ KHÁCH ĐÃ TRỄ GIỜ</div>
          <div className="text-4xl font-extrabold text-rose-700">Trễ {r.minutes} phút</div>
          <div className="text-sm text-slate-700">
            {r.routeName} · đơn {r.code}
          </div>
          <p className="text-sm font-semibold text-slate-700">Quầy vé sẽ xử lý bù giờ với khách.</p>
        </div>
      ))}
    </div>
  )
}
