'use client'

import { useRouter } from 'next/navigation'
import { formatDate, formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { todayVn } from '@/shared/lib/today-vn'
import { type TeamPreset, type TeamRevenue, teamRange, teamTotals } from '../domain/team'

const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const btnOn =
  'px-3 py-1.5 rounded-lg text-xs font-bold border border-amber-500 text-imperial-900 gold-gradient shadow-xs'
const dateIn = 'px-2 py-1.5 text-xs rounded-lg border border-slate-300 bg-white'

const PRESETS: { key: TeamPreset; label: string }[] = [
  { key: 'today', label: 'Hôm nay' },
  { key: 'week', label: 'Tuần này' },
  { key: 'month', label: 'Tháng này' },
]

function Tile({ label, value, sub }: { label: string; value: string; sub?: string | undefined }) {
  return (
    <div className="bg-white rounded-xl border border-slate-200 shadow-xs p-4">
      <div className="text-[11px] font-bold uppercase tracking-wide text-slate-500">{label}</div>
      <div className="text-2xl font-extrabold mt-1 text-slate-900">{value}</div>
      {sub && <div className="text-xs text-slate-500 mt-1">{sub}</div>}
    </div>
  )
}

/** Doanh thu, số chuyến và từng chuyến của tổ mình. SĐT khách luôn che. */
export function TeamRevenueSection({ data }: { data: TeamRevenue }) {
  const router = useRouter()
  const today = todayVn()
  const go = (from: string, to: string) => router.push(`/to-cua-toi?tu=${from}&den=${to}`)
  const active = (p: TeamPreset) => {
    const r = teamRange(p, today)
    return r.from === data.from && r.to === data.to
  }
  const t = teamTotals(data.members)
  const same = data.from === data.to

  return (
    <section className="space-y-4">
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-sm font-bold text-slate-900">
            Doanh thu và chuyến của {data.team} ·{' '}
            {same ? formatDate(data.from) : `${formatDate(data.from)} → ${formatDate(data.to)}`}
          </h3>
          <p className="text-xs text-slate-500">
            Tính các chuyến đã hoàn tất của người trong tổ. Mỗi lần xem SĐT khách đều được ghi nhật ký.
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-2">
          {PRESETS.map((p) => (
            <button
              key={p.key}
              type="button"
              className={active(p.key) ? btnOn : btn}
              onClick={() => {
                const r = teamRange(p.key, today)
                go(r.from, r.to)
              }}
            >
              {p.label}
            </button>
          ))}
          <input
            type="date"
            aria-label="Từ ngày"
            value={data.from}
            max={data.to}
            onChange={(e) => e.target.value && go(e.target.value, data.to)}
            className={dateIn}
          />
          <input
            type="date"
            aria-label="Đến ngày"
            value={data.to}
            min={data.from}
            onChange={(e) => e.target.value && go(data.from, e.target.value)}
            className={dateIn}
          />
        </div>
      </div>

      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <Tile label="Doanh thu tổ" value={formatVnd(t.revenue)} sub="Gồm cả bù giờ" />
        <Tile
          label="Số chuyến"
          value={String(t.trips)}
          sub={t.running > 0 ? `Đang chạy ${t.running}` : undefined}
        />
        <Tile label="Số khách" value={String(t.guests)} />
        <Tile
          label="Bình quân mỗi người"
          value={formatVnd(data.members.length > 0 ? t.revenue / data.members.length : 0)}
          sub={`${data.members.length} người trong tổ`}
        />
      </div>

      <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-x-auto">
        <h4 className="p-4 pb-2 text-sm font-bold">Từng người trong tổ</h4>
        <table className="w-full text-xs">
          <thead className="bg-slate-50 text-slate-500">
            <tr>
              <th className="text-left p-2">Lái xe</th>
              <th className="text-right p-2">Chuyến</th>
              <th className="text-right p-2">Khách</th>
              <th className="text-right p-2">Doanh thu</th>
              <th className="text-right p-2">Đang chạy</th>
            </tr>
          </thead>
          <tbody>
            {data.members.map((m) => (
              <tr key={m.code} className="border-t border-slate-100">
                <td className="p-2 font-semibold text-slate-900">
                  {m.name}
                  {m.leader && <span className="ml-1 text-amber-700">⭐</span>}
                </td>
                <td className="p-2 text-right">{m.trips}</td>
                <td className="p-2 text-right">{m.guests}</td>
                <td className="p-2 text-right font-bold">{formatVnd(m.revenue)}</td>
                <td className="p-2 text-right">{m.running || '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-x-auto">
        <h4 className="p-4 pb-2 text-sm font-bold">Từng chuyến ({data.trips.length})</h4>
        <table className="w-full text-xs">
          <thead className="bg-slate-50 text-slate-500">
            <tr>
              <th className="text-left p-2">Giờ</th>
              <th className="text-left p-2">Lái xe</th>
              <th className="text-left p-2">Mã đơn</th>
              <th className="text-left p-2">Xe</th>
              <th className="text-left p-2">SĐT khách</th>
              <th className="text-right p-2">Khách</th>
              <th className="text-right p-2">Tiền</th>
              <th className="text-left p-2">Trạng thái</th>
            </tr>
          </thead>
          <tbody>
            {data.trips.length === 0 && (
              <tr>
                <td colSpan={8} className="p-4 text-center text-slate-500">
                  Chưa có chuyến nào trong khoảng ngày này
                </td>
              </tr>
            )}
            {data.trips.map((x) => (
              <tr key={x.code} className="border-t border-slate-100">
                <td className="p-2 whitespace-nowrap">{formatTimeDate(x.at)}</td>
                <td className="p-2 font-semibold text-slate-900">{x.driver ?? x.driverCode ?? '—'}</td>
                <td className="p-2 font-mono">{x.code}</td>
                <td className="p-2">{x.car ? `Xe ${x.car}` : '—'}</td>
                <td className="p-2 font-mono">{x.phone || '—'}</td>
                <td className="p-2 text-right">{x.guests}</td>
                <td className="p-2 text-right font-bold">{formatVnd(x.amount + x.overtime)}</td>
                <td className="p-2">
                  <span
                    className={`inline-flex rounded-full px-2.5 py-0.5 font-bold ring-1 ${
                      x.status === 'Hoàn tất'
                        ? 'bg-emerald-100 text-emerald-800 ring-emerald-300'
                        : 'bg-sky-100 text-sky-800 ring-sky-300'
                    }`}
                  >
                    {x.status}
                  </span>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  )
}
