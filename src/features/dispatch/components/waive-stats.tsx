import { formatVnd } from '@/shared/lib/format-vnd'
import { isWaiveOutlier, type WaiveStat } from '../domain/dispatch'

function Table({ title, rows }: { title: string; rows: WaiveStat[] }) {
  return (
    <div>
      <h4 className="text-xs font-bold text-slate-800 mb-1">{title}</h4>
      {rows.length === 0 ? (
        <p className="text-xs text-slate-500">Chưa có số liệu.</p>
      ) : (
        <table className="w-full text-xs">
          <thead>
            <tr className="text-left text-slate-500 border-b border-slate-200">
              <th className="py-1 pr-2">Người</th>
              <th className="py-1 pr-2 text-right">Chuyến</th>
              <th className="py-1 pr-2 text-right">Quá giờ</th>
              <th className="py-1 pr-2 text-right">Bị miễn</th>
              <th className="py-1 pr-2 text-right">Tiền miễn</th>
              <th className="py-1 text-right">Đã thu</th>
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => {
              const flag = isWaiveOutlier(r)
              return (
                <tr
                  key={r.code}
                  className={`border-b border-slate-100 ${flag ? 'bg-rose-50 text-rose-900 font-semibold' : ''}`}
                >
                  <td className="py-1 pr-2">
                    {r.name} {flag ? '⚠' : ''}
                  </td>
                  <td className="py-1 pr-2 text-right">{r.trips}</td>
                  <td className="py-1 pr-2 text-right">{r.over}</td>
                  <td className="py-1 pr-2 text-right">{r.waived}</td>
                  <td className="py-1 pr-2 text-right">{formatVnd(r.waivedAmount)}</td>
                  <td className="py-1 text-right">{formatVnd(r.charged)}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      )}
    </div>
  )
}

/** Thống kê miễn bù giờ theo người (7 ngày) — chỉ giám đốc / kế toán thấy. ⚠ = miễn ≥ 3 chuyến và ≥ 40% số chuyến quá giờ. */
export function WaiveStats({
  from,
  to,
  counters,
  drivers,
}: {
  from: string
  to: string
  counters: WaiveStat[]
  drivers: WaiveStat[]
}) {
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs space-y-4">
      <div>
        <h3 className="text-sm font-bold text-slate-900">
          🕵️ Miễn bù giờ theo người ({from} → {to})
        </h3>
        <p className="text-xs text-slate-500">
          Ai miễn nhiều bất thường sẽ tô đỏ ⚠ (từ 3 chuyến miễn và từ 40% số chuyến quá giờ). Đối chiếu cả
          quầy lẫn lái xe.
        </p>
      </div>
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4">
        <Table title="Theo nhân viên quầy bấm XE VỀ" rows={counters} />
        <Table title="Theo lái xe" rows={drivers} />
      </div>
    </div>
  )
}
