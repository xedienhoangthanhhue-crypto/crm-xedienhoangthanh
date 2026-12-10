'use client'

import { useRouter } from 'next/navigation'
import { useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import { exportCtvAction } from '../actions'
import { type CtvReport, conversion, type Preset, presetRange, totals } from '../domain/commission'

const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const PRESETS: { key: Preset; label: string }[] = [
  { key: 'today', label: 'Hôm nay' },
  { key: 'week', label: 'Tuần này' },
  { key: 'month', label: 'Tháng này' },
]

/** CTV & hoa hồng (M10): bảng theo CTV và kỳ; CTV chỉ thấy số của mình. Số tiền do máy chủ tính. */
export function CommissionScreen({
  report,
  today,
  canExport,
}: {
  report: CtvReport
  today: string
  canExport: boolean
}) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const t = totals(report.rows)
  const go = (from: string, to: string) => router.push(`/ctv?from=${from}&to=${to}`)

  function download() {
    start(async () => {
      const res = await safeAction(exportCtvAction({ from: report.from, to: report.to }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      const url = URL.createObjectURL(new Blob([res.data.csv], { type: 'text/csv;charset=utf-8' }))
      const a = document.createElement('a')
      a.href = url
      a.download = `bao_cao_ctv_${report.from}_${report.to}.csv`
      a.click()
      setTimeout(() => URL.revokeObjectURL(url), 1000)
      toast(`Đã xuất ${res.data.rows} cộng tác viên`, 'success')
    })
  }

  return (
    <div className="space-y-6">
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-sm font-bold text-slate-900">
            {report.scope === 'own' ? 'Hoa hồng của tôi' : 'Hoa hồng cộng tác viên'}
          </h3>
          <p className="text-xs text-slate-500">
            Hoa hồng = số xe × mức của từng CTV, chốt khi đơn Hoàn tất. Đơn hủy không có hoa hồng.
          </p>
        </div>
        <div className="flex items-center gap-2 flex-wrap">
          {PRESETS.map((p) => (
            <button
              key={p.key}
              type="button"
              className={btn}
              onClick={() => {
                const r = presetRange(p.key, today)
                go(r.from, r.to)
              }}
            >
              {p.label}
            </button>
          ))}
          <input
            type="date"
            aria-label="Từ ngày"
            value={report.from}
            max={report.to}
            onChange={(e) => e.target.value && go(e.target.value, report.to)}
            className="px-2 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
          />
          <span className="text-xs text-slate-500">→</span>
          <input
            type="date"
            aria-label="Đến ngày"
            value={report.to}
            min={report.from}
            onChange={(e) => e.target.value && go(report.from, e.target.value)}
            className="px-2 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
          />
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
        </div>
      </div>

      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
        {[
          [
            'Hoa hồng đã chốt',
            formatVnd(t.commission),
            `Dự kiến thêm ${formatVnd(t.pendingCommission)}`,
            'text-emerald-700',
          ],
          ['Doanh thu mang về', formatVnd(t.revenue), `${t.orders} đơn · ${t.cars} xe`, 'text-imperial-900'],
          ['Khách CTV ghi', String(t.leads), `${t.bought} khách đã mua`, 'text-slate-900'],
          [
            'Tỉ lệ chuyển đổi',
            t.conversion === null ? '—' : `${t.conversion}%`,
            'khách mua / khách ghi',
            'text-amber-700',
          ],
        ].map(([label, value, sub, tone]) => (
          <div key={label} className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
            <p className="text-[11px] font-semibold text-slate-500 uppercase">{label}</p>
            <p className={`text-xl font-extrabold ${tone}`}>{value}</p>
            <p className="text-[11px] text-slate-500">{sub}</p>
          </div>
        ))}
      </div>

      <section className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-x-auto">
        <table className="w-full text-xs">
          <thead className="bg-slate-50 text-slate-500">
            <tr>
              <th className="text-left p-2">CTV</th>
              <th className="text-right p-2">Khách ghi</th>
              <th className="text-right p-2">Khách mua</th>
              <th className="text-right p-2">Chuyển đổi</th>
              <th className="text-right p-2">Đơn</th>
              <th className="text-right p-2">Xe</th>
              <th className="text-right p-2">Doanh thu</th>
              <th className="text-right p-2">Mức/xe</th>
              <th className="text-right p-2">Hoa hồng chốt</th>
              <th className="text-right p-2">Dự kiến</th>
            </tr>
          </thead>
          <tbody>
            {report.rows.length === 0 && (
              <tr>
                <td colSpan={10} className="p-4 text-center text-slate-500">
                  Chưa có số liệu trong kỳ này
                </td>
              </tr>
            )}
            {report.rows.map((r) => {
              const c = conversion(r)
              return (
                <tr key={r.code} className="border-t border-slate-100">
                  <td className="p-2 font-semibold">
                    {r.name}
                    <span className="block font-mono font-normal text-slate-500">
                      {r.code}
                      {r.active ? '' : ' · đã nghỉ'}
                    </span>
                  </td>
                  <td className="p-2 text-right">{r.leads}</td>
                  <td className="p-2 text-right">{r.bought}</td>
                  <td className="p-2 text-right">{c === null ? '—' : `${c}%`}</td>
                  <td className="p-2 text-right">{r.orders}</td>
                  <td className="p-2 text-right">{r.cars}</td>
                  <td className="p-2 text-right">{formatVnd(r.revenue)}</td>
                  <td className="p-2 text-right">{formatVnd(r.rate)}</td>
                  <td className="p-2 text-right font-bold text-emerald-700">{formatVnd(r.commission)}</td>
                  <td className="p-2 text-right text-slate-500">{formatVnd(r.pendingCommission)}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      </section>
    </div>
  )
}
