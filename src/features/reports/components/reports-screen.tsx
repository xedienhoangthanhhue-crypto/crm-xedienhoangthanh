'use client'

import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import { exportReportAction } from '../actions'
import {
  barWidth,
  type Dashboard,
  deltaPct,
  deltaText,
  type Named,
  type Preset,
  presetRange,
  type Report,
  type Trips,
} from '../domain/reports'

const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const dateIn = 'px-2 py-1.5 text-xs rounded-lg border border-slate-300 bg-white'

function Kpi({
  label,
  value,
  sub,
  tone = 'text-slate-900',
}: {
  label: string
  value: string
  sub?: string
  tone?: string
}) {
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <p className="text-[11px] font-semibold text-slate-500 uppercase">{label}</p>
      <p className={`text-xl font-extrabold ${tone}`}>{value}</p>
      {sub && <p className="text-[11px] text-slate-500">{sub}</p>}
    </div>
  )
}

function Bars({
  title,
  rows,
  money = true,
}: {
  title: string
  rows: { name: string; value: number; sub?: string }[]
  money?: boolean
}) {
  const max = Math.max(0, ...rows.map((r) => r.value))
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <h4 className="text-sm font-bold mb-2">{title}</h4>
      {rows.length === 0 && <p className="text-xs text-slate-500">Chưa có số liệu</p>}
      <ul className="space-y-1.5">
        {rows.map((r) => (
          <li key={r.name} className="text-xs">
            <div className="flex justify-between gap-2">
              <span className="truncate">{r.name}</span>
              <span className="font-semibold">
                {money ? formatVnd(r.value) : r.value}
                {r.sub ? ` · ${r.sub}` : ''}
              </span>
            </div>
            <div className="h-1.5 bg-slate-100 rounded">
              <div
                className="h-1.5 rounded bg-imperial-600"
                style={{ width: `${barWidth(r.value, max)}%` }}
              />
            </div>
          </li>
        ))}
      </ul>
    </div>
  )
}
const named = (rows: Named[]) => rows.map((r) => ({ name: r.name, value: r.revenue, sub: `${r.orders} đơn` }))
const tripRows = (rows: Trips[]) => rows.map((r) => ({ name: r.name, value: r.trips }))

type Props = {
  tab: 'overview' | 'report'
  today: string
  dashboard: Dashboard | null
  report: Report | null
  canReport: boolean
  canExport: boolean
  from: string
  to: string
}

/** Tổng quan (một ngày) + Báo cáo (kỳ bất kỳ, so kỳ trước). Số liệu tính ở máy chủ, màn này không tải danh sách đơn. */
export function ReportsScreen({ tab, today, dashboard, report, canReport, canExport, from, to }: Props) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [f, setF] = useState(from)
  const [t, setT] = useState(to)
  const go = (a: string, b: string) => router.push(`/tong-quan?tab=report&from=${a}&to=${b}`)

  function download() {
    if (!report) return
    start(async () => {
      const res = await safeAction(exportReportAction({ from: report.from, to: report.to }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      const url = URL.createObjectURL(new Blob([res.data.csv], { type: 'text/csv;charset=utf-8' }))
      const a = document.createElement('a')
      a.href = url
      a.download = `bao_cao_${report.from}_${report.to}.csv`
      a.click()
      setTimeout(() => URL.revokeObjectURL(url), 1000)
      toast('Đã xuất báo cáo', 'success')
    })
  }

  const tabs = (
    <div className="flex gap-2">
      <button
        type="button"
        onClick={() => router.push('/tong-quan')}
        className={`px-4 py-2 rounded-lg text-sm font-bold ${tab === 'overview' ? 'text-imperial-900 gold-gradient' : 'bg-white border border-slate-300'}`}
      >
        Tổng quan
      </button>
      {canReport && (
        <button
          type="button"
          onClick={() => go(presetRange('month', today).from, today)}
          className={`px-4 py-2 rounded-lg text-sm font-bold ${tab === 'report' ? 'text-imperial-900 gold-gradient' : 'bg-white border border-slate-300'}`}
        >
          Báo cáo
        </button>
      )}
    </div>
  )

  if (tab === 'report' && report) {
    const rows: [string, number, number, boolean][] = [
      ['Doanh thu', report.cur.revenue, report.prev.revenue, true],
      ['Đơn', report.cur.orders, report.prev.orders, false],
      ['Khách', report.cur.guests, report.prev.guests, false],
      ['Chuyến hoàn thành', report.cur.done, report.prev.done, false],
    ]
    return (
      <div className="space-y-6">
        {tabs}
        <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center gap-2">
          {(['today', 'week', 'month', 'year'] as Preset[]).map((p) => (
            <button
              key={p}
              type="button"
              className={btn}
              onClick={() => {
                const r = presetRange(p, today)
                go(r.from, r.to)
              }}
            >
              {{ today: 'Hôm nay', week: 'Tuần này', month: 'Tháng này', year: 'Năm nay' }[p]}
            </button>
          ))}
          <input
            type="date"
            aria-label="Từ ngày"
            className={dateIn}
            value={f}
            max={t}
            onChange={(e) => setF(e.target.value)}
          />
          <span className="text-xs">→</span>
          <input
            type="date"
            aria-label="Đến ngày"
            className={dateIn}
            value={t}
            min={f}
            onChange={(e) => setT(e.target.value)}
          />
          <button type="button" className={btn} onClick={() => f && t && go(f, t)}>
            Xem
          </button>
          {canExport && (
            <button
              type="button"
              disabled={pending}
              onClick={download}
              className="px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient disabled:opacity-60"
            >
              {pending ? 'Đang xuất…' : '⬇ Xuất Excel'}
            </button>
          )}
          <span className="text-[11px] text-slate-500 ml-auto">
            So với {report.prevFrom} → {report.prevTo}
          </span>
        </div>
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
          {rows.map(([label, c, p, money]) => {
            const d = deltaPct(c, p)
            return (
              <Kpi
                key={label}
                label={label}
                value={money ? formatVnd(c) : String(c)}
                sub={`Kỳ trước ${money ? formatVnd(p) : p} · ${deltaText(d)}`}
                tone={d !== null && d < 0 ? 'text-rose-700' : 'text-emerald-700'}
              />
            )
          })}
        </div>
        <div className="grid lg:grid-cols-2 gap-4">
          <Bars title="Theo nguồn khách" rows={named(report.sources)} />
          <Bars title="Theo gói" rows={named(report.routes)} />
          <Bars title="Theo quầy" rows={named(report.counters)} />
          <Bars title="Theo CTV" rows={named(report.ctvs)} />
          <Bars title="Số chuyến theo xe (đơn Hoàn tất)" rows={tripRows(report.cars)} money={false} />
          <Bars title="Số chuyến theo lái xe (đơn Hoàn tất)" rows={tripRows(report.drivers)} money={false} />
        </div>
      </div>
    )
  }

  if (!dashboard)
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được số liệu. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  const d = dashboard
  const a = d.alerts
  return (
    <div className="space-y-6">
      {tabs}
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex items-center justify-between gap-3 flex-wrap">
        <p className="text-xs text-slate-500">
          Ngày {d.day.split('-').reverse().join('/')} (giờ Việt Nam). Đơn hủy không tính.
        </p>
        <input
          type="date"
          aria-label="Chọn ngày"
          className={dateIn}
          value={d.day}
          max={today}
          onChange={(e) => e.target.value && router.push(`/tong-quan?day=${e.target.value}`)}
        />
      </div>
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <Kpi
          label="Doanh thu"
          value={formatVnd(d.kpi.revenue)}
          sub={`${d.kpi.done} chuyến hoàn thành`}
          tone="text-emerald-700"
        />
        <Kpi label="Số khách" value={String(d.kpi.guests)} sub={`${d.kpi.cars} xe`} />
        <Kpi label="Số đơn" value={String(d.kpi.orders)} />
        <Kpi
          label="Hàng chờ"
          value={String(d.waiting)}
          sub="đơn chờ điều xe"
          tone={d.waiting > 0 ? 'text-amber-700' : 'text-slate-900'}
        />
        <Kpi label="Xe đang chạy" value={String(d.fleet.running)} tone="text-blue-700" />
        <Kpi label="Xe sẵn sàng" value={String(d.fleet.ready)} tone="text-emerald-700" />
        <Kpi label="Xe đang sạc / bảo trì" value={`${d.fleet.charging} / ${d.fleet.maintenance}`} />
        <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
          <p className="text-[11px] font-semibold text-slate-500 uppercase">Cảnh báo</p>
          <ul className="text-xs space-y-0.5 mt-1">
            <li className={a.overtime ? 'text-rose-700 font-bold' : 'text-slate-500'}>
              ⏱ {a.overtime} chuyến quá giờ
            </li>
            <li className={a.waitingLong ? 'text-amber-700 font-bold' : 'text-slate-500'}>
              ⌛ {a.waitingLong} đơn chờ trên 10 phút
            </li>
            <li className={a.lowBattery ? 'text-rose-700 font-bold' : 'text-slate-500'}>
              🔋 {a.lowBattery} xe pin ≤ 20%
            </li>
          </ul>
        </div>
      </div>
      <div className="grid lg:grid-cols-2 gap-4">
        <Bars
          title="Doanh thu theo giờ"
          rows={d.hours.map((h) => ({ name: `${h.hour}h`, value: h.revenue, sub: `${h.orders} đơn` }))}
        />
        <Bars title="Theo nguồn khách" rows={named(d.sources)} />
        <Bars title="Theo gói" rows={named(d.routes)} />
        <Bars title="Theo CTV" rows={named(d.ctvs)} />
      </div>
      <section className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-x-auto">
        <h4 className="p-4 text-sm font-bold border-b border-slate-100">Tổng kết theo ngày (30 ngày)</h4>
        <table className="w-full text-xs">
          <thead className="bg-slate-50 text-slate-500">
            <tr>
              <th className="text-left p-2">Ngày</th>
              <th className="text-right p-2">Đơn</th>
              <th className="text-right p-2">Khách</th>
              <th className="text-right p-2">Hoàn tất</th>
              <th className="text-right p-2">Doanh thu</th>
            </tr>
          </thead>
          <tbody>
            {d.days.map((r) => (
              <tr key={r.day} className="border-t border-slate-100">
                <td className="p-2">{r.day.slice(0, 10).split('-').reverse().join('/')}</td>
                <td className="p-2 text-right">{r.orders}</td>
                <td className="p-2 text-right">{r.guests}</td>
                <td className="p-2 text-right">{r.done}</td>
                <td className="p-2 text-right font-semibold">{formatVnd(r.revenue)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </section>
    </div>
  )
}
