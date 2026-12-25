'use client'

import { useRouter } from 'next/navigation'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { type OvertimeRow, overtimeTotals } from '../domain/dispatch'

/**
 * Đối chiếu bù giờ giữa 2 quầy: tiền thu ở một quầy nhưng quầy kia cũng thấy ai bấm XE VỀ,
 * thu bao nhiêu, trần máy chủ, miễn vì sao. Chỉ xem, không sửa được.
 */
export function OvertimeReport({ day, rows }: { day: string; rows: OvertimeRow[] }) {
  const router = useRouter()
  const t = overtimeTotals(rows)
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
        <div>
          <h3 className="text-sm font-bold text-slate-900">⏱ Bù giờ — đối chiếu giữa 2 quầy</h3>
          <p className="text-xs text-slate-500">
            Quầy Thái Hòa và Hiển Nhơn cùng xem: ai bấm XE VỀ, đã thu bao nhiêu, có miễn không và vì sao.
          </p>
        </div>
        <input
          type="date"
          aria-label="Chọn ngày"
          value={day}
          onChange={(e) => e.target.value && router.push(`/dieu-xe?ngay=${e.target.value}`)}
          className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
        />
      </div>
      {rows.length === 0 ? (
        <div className="p-4 text-center bg-slate-50 border border-slate-200 rounded-xl text-xs text-slate-500">
          Ngày này không có chuyến nào quá giờ.
        </div>
      ) : (
        <>
          <div className="grid grid-cols-3 gap-2 mb-3 text-center">
            <div className="rounded-xl bg-emerald-50 border border-emerald-200 p-2">
              <div className="text-[11px] text-slate-500">Đã thu</div>
              <div className="font-extrabold text-emerald-700">{formatVnd(t.charged)}</div>
            </div>
            <div className="rounded-xl bg-slate-50 border border-slate-200 p-2">
              <div className="text-[11px] text-slate-500">Theo máy chủ tính</div>
              <div className="font-extrabold text-slate-900">{formatVnd(t.max)}</div>
            </div>
            <div
              className={`rounded-xl border p-2 ${t.reduced ? 'bg-amber-50 border-amber-200' : 'bg-slate-50 border-slate-200'}`}
            >
              <div className="text-[11px] text-slate-500">Đơn giảm / miễn</div>
              <div className={`font-extrabold ${t.reduced ? 'text-amber-700' : 'text-slate-900'}`}>
                {t.reduced} · {formatVnd(t.max - t.charged)}
              </div>
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead>
                <tr className="text-left text-slate-500 border-b border-slate-200">
                  <th className="py-2 pr-2">Đơn / giờ về</th>
                  <th className="py-2 pr-2">Gói · xe · lái xe</th>
                  <th className="py-2 pr-2 text-right">Quá</th>
                  <th className="py-2 pr-2 text-right">Máy chủ tính</th>
                  <th className="py-2 pr-2 text-right">Đã thu</th>
                  <th className="py-2">Ai bấm XE VỀ · ghi chú</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((r) => {
                  const cut = r.charged < r.max
                  return (
                    <tr
                      key={r.code}
                      className={`border-b border-slate-100 align-top ${cut ? 'bg-amber-50/60' : ''}`}
                    >
                      <td className="py-2 pr-2">
                        <div className="font-bold text-imperial-800">{r.code}</div>
                        <div className="text-[11px] text-slate-500">{formatTimeDate(r.endedAt)}</div>
                      </td>
                      <td className="py-2 pr-2">
                        {r.routeName.replace(/\s*\(.*\)\s*$/, '')}
                        <div className="text-[11px] text-slate-500">
                          Xe {r.cars || '—'} · {r.guests} khách
                        </div>
                        {r.drivers ? (
                          <div className="text-[11px] font-semibold text-slate-700">🧑‍✈️ {r.drivers}</div>
                        ) : null}
                      </td>
                      <td className="py-2 pr-2 text-right">{r.overtimeMin} phút</td>
                      <td className="py-2 pr-2 text-right">{formatVnd(r.max)}</td>
                      <td
                        className={`py-2 pr-2 text-right font-bold ${cut ? 'text-amber-700' : 'text-emerald-700'}`}
                      >
                        {formatVnd(r.charged)}
                      </td>
                      <td className="py-2">
                        {r.by ? r.by : <span className="text-slate-500">Lái xe báo trả khách</span>}
                        {r.counter ? (
                          <div className="text-[11px] text-slate-500">Vé bán tại {r.counter}</div>
                        ) : null}
                        {cut && r.reason ? (
                          <div className="text-[11px] font-semibold text-amber-800">Lý do: {r.reason}</div>
                        ) : null}
                        {cut && !r.reason ? (
                          <div className="text-[11px] font-semibold text-rose-700">
                            Chưa thu đủ, chưa có lý do
                          </div>
                        ) : null}
                      </td>
                    </tr>
                  )
                })}
              </tbody>
            </table>
          </div>
        </>
      )}
    </div>
  )
}
