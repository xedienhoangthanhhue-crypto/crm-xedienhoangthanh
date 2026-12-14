'use client'

import { useRouter } from 'next/navigation'
import { useEffect, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import { exportCounterReportAction } from '../actions'
import type { CounterGroup, CounterReport } from '../domain/counter'
import { type Preset, presetRange } from '../domain/reports'
import { ReportTabs } from './report-tabs'

const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const btnOn =
  'px-3 py-1.5 rounded-lg text-xs font-bold border border-amber-500 text-imperial-900 gold-gradient shadow-xs'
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

function Table({ title, rows, extra }: { title: string; rows: CounterGroup[]; extra?: boolean }) {
  return (
    <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-hidden">
      <h4 className="px-4 py-2.5 text-sm font-bold bg-slate-50 border-b border-slate-200">{title}</h4>
      {rows.length === 0 ? (
        <p className="p-4 text-xs text-slate-500">Chưa có số liệu</p>
      ) : (
        <table className="w-full text-xs">
          <thead className="text-slate-500">
            <tr className="text-left">
              <th className="px-4 py-1.5 font-semibold">Tên</th>
              <th className="px-2 py-1.5 font-semibold text-right">Đơn</th>
              {extra && <th className="px-2 py-1.5 font-semibold text-right">Khách</th>}
              {extra && <th className="px-2 py-1.5 font-semibold text-right">Xe</th>}
              <th className="px-4 py-1.5 font-semibold text-right">Tiền</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {rows.map((r) => (
              <tr key={`${r.code ?? ''}${r.name}`}>
                <td className="px-4 py-1.5">{r.name}</td>
                <td className="px-2 py-1.5 text-right">{r.orders}</td>
                {extra && <td className="px-2 py-1.5 text-right">{r.guests ?? ''}</td>}
                {extra && <td className="px-2 py-1.5 text-right">{r.cars ?? ''}</td>}
                <td className="px-4 py-1.5 text-right font-semibold">{formatVnd(r.amount)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  )
}

type Props = {
  today: string
  report: CounterReport
  canReport: boolean
  canExport: boolean
  from: string
  to: string
}

/** Báo cáo quầy vé: tiền, số xe đi, số lượng từng gói, từng đơn; xuất file Excel (.xlsx). Số liệu tính ở máy chủ. */
export function CounterReportScreen({ today, report, canReport, canExport, from, to }: Props) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [loading, startNav] = useTransition()
  const [f, setF] = useState(from)
  const [t, setT] = useState(to)
  const s = report.summary
  useEffect(() => {
    setF(from)
    setT(to)
  }, [from, to])
  const go = (a: string, b: string) => {
    setF(a)
    setT(b)
    startNav(() => router.push(`/tong-quan?tab=counter&from=${a}&to=${b}`))
  }

  const isActive = (p: Preset) => {
    const r = presetRange(p, today)
    if (p !== 'today' && from === today && to === today) return false
    if (p === 'month' && presetRange('week', today).from === r.from && presetRange('week', today).to === r.to)
      return false
    return r.from === from && r.to === to
  }

  function download() {
    start(async () => {
      const res = await safeAction(exportCounterReportAction({ from: report.from, to: report.to }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      const bytes = Uint8Array.from(atob(res.data.file), (ch) => ch.charCodeAt(0))
      const url = URL.createObjectURL(
        new Blob([bytes], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }),
      )
      const a = document.createElement('a')
      a.href = url
      a.download = res.data.name
      a.click()
      setTimeout(() => URL.revokeObjectURL(url), 1000)
      toast('Đã xuất file báo cáo', 'success')
    })
  }

  return (
    <div className={`space-y-6 ${loading ? 'opacity-60 pointer-events-none' : ''}`} aria-busy={loading}>
      <ReportTabs tab="counter" today={today} canReport={canReport} canCounter />
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center gap-2">
        {(['today', 'week', 'month'] as Preset[]).map((p) => (
          <button
            key={p}
            type="button"
            aria-pressed={isActive(p)}
            className={isActive(p) ? btnOn : btn}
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
          {loading ? 'Đang tải…' : 'Xem'}
        </button>
        {canExport && (
          <button
            type="button"
            disabled={pending}
            onClick={download}
            className="px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient disabled:opacity-60"
          >
            {pending ? 'Đang xuất…' : '⬇ Xuất file Excel (.xlsx)'}
          </button>
        )}
        <span className="text-[11px] text-slate-500 ml-auto">Tối đa 3 tháng mỗi lần xem</span>
      </div>

      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <Kpi
          label="Tổng tiền vé"
          value={formatVnd(s.amount)}
          sub={`${s.orders} đơn · ${s.guests} khách`}
          tone="text-emerald-700"
        />
        <Kpi
          label="Số xe đi"
          value={String(s.cars)}
          sub={`${s.done} hoàn tất · ${s.running} đang chạy · ${s.waiting} chờ xe`}
        />
        <Kpi label="Tiền mặt" value={formatVnd(s.cash)} />
        <Kpi label="Chuyển khoản" value={formatVnd(s.transfer)} />
        <Kpi label="Tiền bù giờ" value={formatVnd(s.overtimeAmount)} sub="Cộng thêm ngoài tiền vé" />
        <Kpi
          label="Đơn hủy"
          value={String(s.cancelled)}
          sub={`${formatVnd(s.cancelledAmount)} hoàn lại khách`}
          tone={s.cancelled > 0 ? 'text-rose-700' : 'text-slate-900'}
        />
      </div>

      <div className="grid lg:grid-cols-2 gap-4">
        <Table title="Từng gói: số lượng và tiền" rows={report.routes} extra />
        <Table title="Theo cách thanh toán" rows={report.payments} />
        <Table title="Theo quầy" rows={report.counters} extra />
        <Table title="Theo nguồn khách" rows={report.sources} extra />
      </div>

      <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-hidden">
        <h4 className="px-4 py-2.5 text-sm font-bold bg-slate-50 border-b border-slate-200">
          Chi tiết từng đơn ({report.rows.length}/{report.rowsTotal})
          {report.rowsTotal > report.rows.length && (
            <span className="ml-2 font-normal text-amber-700">
              Chỉ hiện {report.rowsLimit} đơn mới nhất, xuất file để lấy thêm
            </span>
          )}
        </h4>
        <div className="overflow-x-auto">
          <table className="w-full text-xs whitespace-nowrap">
            <thead className="text-slate-500">
              <tr className="text-left">
                {[
                  'Mã đơn',
                  'Giờ bán',
                  'Quầy',
                  'Gói',
                  'Khách',
                  'Xe',
                  'Tiền',
                  'Thanh toán',
                  'Nguồn',
                  'Trạng thái',
                  'Xe / Lái xe',
                ].map((h) => (
                  <th key={h} className="px-3 py-1.5 font-semibold">
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {report.rows.map((o) => (
                <tr key={o.code} className={o.status === 'Hủy' ? 'bg-rose-50 text-slate-500' : ''}>
                  <td className="px-3 py-1.5 font-mono font-semibold">{o.code}</td>
                  <td className="px-3 py-1.5">{formatDateTime(o.createdAt)}</td>
                  <td className="px-3 py-1.5">{o.counter}</td>
                  <td className="px-3 py-1.5">{o.route}</td>
                  <td className="px-3 py-1.5">
                    {o.guests} · <span className="font-mono">{o.phone}</span>
                  </td>
                  <td className="px-3 py-1.5 text-right">{o.cars}</td>
                  <td className="px-3 py-1.5 text-right font-semibold">
                    {formatVnd(o.amount)}
                    {o.overtimeAmount > 0 && (
                      <span className="text-amber-700"> +{formatVnd(o.overtimeAmount)}</span>
                    )}
                  </td>
                  <td className="px-3 py-1.5">{o.payment}</td>
                  <td className="px-3 py-1.5">
                    {o.source}
                    {o.ctv ? ` · ${o.ctv}` : ''}
                  </td>
                  <td className="px-3 py-1.5">{o.status}</td>
                  <td className="px-3 py-1.5">{[o.vehicles, o.drivers].filter(Boolean).join(' · ')}</td>
                </tr>
              ))}
              {report.rows.length === 0 && (
                <tr>
                  <td colSpan={11} className="p-4 text-center text-slate-500">
                    Không có đơn nào trong kỳ này.
                  </td>
                </tr>
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  )
}
