import { WAIT_ALERT_MIN, type WaitingTicket, waitedMinutes } from '../domain/driver'
import { type GroupInfo, groupInfos } from '../domain/groups'

function Row({
  t,
  nowMs,
  index,
  group,
}: {
  t: WaitingTicket
  nowMs: number
  index: number
  group: GroupInfo | null
}) {
  const waited = waitedMinutes(t.createdAt, nowMs)
  const late = waited >= WAIT_ALERT_MIN
  return (
    <li
      className={`rounded-xl border p-3 text-sm space-y-1.5 ${
        group
          ? `${group.color.card} border-l-8 ${group.color.stripe}`
          : late
            ? 'bg-rose-50 border-rose-300'
            : 'bg-white border-slate-200'
      }`}
    >
      <div className="flex items-center gap-2 flex-wrap">
        <span className="grid place-items-center min-w-8 h-8 px-1.5 rounded-lg bg-amber-500 text-slate-950 font-extrabold">
          {index + 1}
        </span>
        <span
          className={`font-extrabold text-lg tracking-wide ${t.phone ? 'text-slate-900' : 'text-slate-400 text-sm font-semibold'}`}
        >
          📞 {t.phone || 'Chưa có SĐT'}
        </span>
        <span
          className={`px-2.5 py-1 rounded-lg font-extrabold ${late ? 'bg-rose-600 text-white' : waited >= 5 ? 'bg-amber-400 text-slate-950' : 'bg-emerald-600 text-white'}`}
        >
          ⏱ Chờ {waited} phút
        </span>
        {group && (
          <span className={`px-2.5 py-1 rounded-lg font-extrabold text-xs ${group.color.badge}`}>
            ĐOÀN {group.letter} · {group.size} xe · còn {group.waiting} vé chờ
          </span>
        )}
        <span className="px-2 py-0.5 rounded bg-slate-100 text-slate-800 font-bold text-xs">
          1 xe
          {t.groupSize && t.groupSize > 1 ? ` (xe ${t.groupSeq}/${t.groupSize} của đoàn)` : ''}
        </span>
      </div>
      <div className="text-xs text-slate-600">
        {t.routeName} · {t.guests} khách · 📍 đón tại <strong>{t.pickup}</strong> · vé {t.code}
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
  const groups = groupInfos(tickets)
  return (
    <section aria-label="Khách đang chờ xe" className="space-y-2">
      <h2 className="text-sm font-extrabold text-slate-800">
        👥 Khách đang chờ xe ({tickets.length}) — chờ lâu nhất đón trước
      </h2>
      {groups.size > 0 && (
        <p className="text-xs font-semibold text-slate-700">
          Các vé cùng màu là cùng một đoàn: đoàn nhiều xe phải đủ xe mới chạy.
        </p>
      )}
      <ul className="space-y-2">
        {tickets.map((t, i) => (
          <Row
            key={t.code}
            t={t}
            nowMs={nowMs}
            index={i}
            group={t.groupId ? (groups.get(t.groupId) ?? null) : null}
          />
        ))}
      </ul>
    </section>
  )
}
