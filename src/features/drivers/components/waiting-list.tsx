import { WAIT_ALERT_MIN, type WaitingTicket, waitedMinutes } from '../domain/driver'

function Row({ t, nowMs, first }: { t: WaitingTicket; nowMs: number; first: boolean }) {
  const waited = waitedMinutes(t.createdAt, nowMs)
  const late = waited >= WAIT_ALERT_MIN
  return (
    <li
      className={`rounded-xl border p-3 text-sm space-y-1 ${late ? 'bg-rose-50 border-rose-300' : 'bg-white border-slate-200'}`}
    >
      <div className="flex items-center justify-between gap-2">
        <span className="font-extrabold text-slate-900">
          {first ? '⭐ ' : ''}
          {t.customer} · {t.guests} khách
          {t.groupSize && t.groupSize > 1 ? ` · xe ${t.groupSeq}/${t.groupSize} của đoàn` : ''}
        </span>
        <span className={`font-bold ${late ? 'text-rose-700' : 'text-slate-500'}`}>
          {late ? '🔥 ' : ''}chờ {waited} phút
        </span>
      </div>
      <div className="text-xs text-slate-600">
        {t.routeName} · đón tại {t.pickup} · vé {t.code}
        {t.phone ? ` · 📞 ${t.phone}` : ''}
      </div>
    </li>
  )
}

/** Khách đang chờ xe, xếp theo giờ mua vé: chờ lâu nhất đón trước (lái xe tự thống nhất với nhau). */
export function WaitingList({ tickets, nowMs }: { tickets: WaitingTicket[]; nowMs: number }) {
  if (tickets.length === 0) {
    return (
      <div className="rounded-xl border border-slate-200 bg-white p-3 text-sm text-slate-600">
        Chưa có khách chờ xe.
      </div>
    )
  }
  return (
    <section aria-label="Khách đang chờ xe" className="space-y-2">
      <h2 className="text-sm font-extrabold text-slate-800">
        👥 Khách đang chờ xe ({tickets.length}) — chờ lâu nhất đón trước
      </h2>
      <ul className="space-y-2">
        {tickets.map((t, i) => (
          <Row key={t.code} t={t} nowMs={nowMs} first={i === 0} />
        ))}
      </ul>
    </section>
  )
}
