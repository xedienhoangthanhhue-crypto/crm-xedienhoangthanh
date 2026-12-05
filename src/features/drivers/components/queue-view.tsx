import { type DriverRow, queueOf, queueSpot } from '../domain/driver'

function Neighbor({ title, row }: { title: string; row: DriverRow | null }) {
  return (
    <div className="flex-1 rounded-xl border border-slate-200 bg-white p-3">
      <div className="text-[11px] font-bold text-slate-500">{title}</div>
      {row ? (
        <>
          <div className="font-extrabold text-slate-900 leading-tight">{row.fullName}</div>
          <div className="text-xs text-slate-600">Xe {row.carCode}</div>
        </>
      ) : (
        <div className="text-sm text-slate-400">Không có</div>
      )}
    </div>
  )
}

/** Chờ lượt: vị trí của mình, người đi trước / đi sau, và cả hàng (mở/đóng). */
export function QueueView({ rows, myCode, waiting }: { rows: DriverRow[]; myCode: string; waiting: number }) {
  const queue = queueOf(rows)
  const spot = queueSpot(queue, myCode)
  return (
    <div className="space-y-3">
      <div className="rounded-2xl bg-emerald-50 border border-emerald-300 p-4 text-center">
        <div className="text-sm font-bold text-emerald-800">Bạn đang SẴN SÀNG — chờ quầy vé gọi</div>
        <div className="text-5xl font-extrabold text-emerald-700 mt-1">
          {spot ? `${spot.position}/${spot.total}` : '—'}
        </div>
        <div className="text-xs text-emerald-800 mt-1">
          {spot?.position === 1
            ? 'Bạn báo sẵn sàng sớm nhất'
            : 'thứ tự báo sẵn sàng (chỉ tham khảo, quầy vé chọn người chạy)'}
        </div>
        {waiting > 0 && (
          <div className="mt-2 text-sm font-bold text-rose-700">
            🔥 Đang có {waiting} đơn chờ — quầy vé sẽ gọi
          </div>
        )}
      </div>
      <div className="flex gap-2">
        <Neighbor title="⬆️ Trên bạn (đi trước)" row={spot?.ahead ?? null} />
        <Neighbor title="⬇️ Dưới bạn (đi sau)" row={spot?.behind ?? null} />
      </div>
      <details className="rounded-xl border border-slate-200 bg-white">
        <summary className="cursor-pointer p-3 text-sm font-bold text-slate-800">
          📋 Xem các lái xe đang sẵn sàng ({queue.length} người)
        </summary>
        <ol className="divide-y divide-slate-100 text-sm">
          {queue.map((r, i) => (
            <li
              key={r.staffCode}
              className={`flex items-center gap-2 px-3 py-2 ${r.staffCode === myCode ? 'bg-emerald-100 font-bold' : ''}`}
            >
              <span className="w-6 text-slate-500">{i + 1}</span>
              <span className="flex-1">{r.fullName}</span>
              <span className="text-xs text-slate-600">Xe {r.carCode}</span>
            </li>
          ))}
          {queue.length === 0 && <li className="px-3 py-2 text-slate-500">Hàng đang trống</li>}
        </ol>
      </details>
    </div>
  )
}
