import { DispatchScreen, OvertimeReport, TripFeed, WaiveStats } from '@/features/dispatch'
import {
  getDispatchBoard,
  getOvertimeReport,
  getRoadCash,
  getTripFeed,
  getWaiveStats,
} from '@/features/dispatch/server'
import { requireView } from '@/features/shell'

export default async function DieuXePage({ searchParams }: { searchParams: Promise<{ ngay?: string }> }) {
  const { ngay } = await searchParams
  const access = await requireView('dispatch')
  const has = (k: string) => access.permissions.includes(k)
  const [board, roadCash, overtime, feed, stats] = await Promise.all([
    getDispatchBoard(),
    has('finance.mark_paid') ? getRoadCash() : Promise.resolve([]),
    getOvertimeReport(ngay),
    getTripFeed(ngay),
    has('report.view') ? getWaiveStats() : Promise.resolve(null),
  ])
  if (!board) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được bảng điều xe. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <div className="space-y-6">
      <DispatchScreen
        board={board}
        roadCash={roadCash}
        canAssign={has('dispatch.assign')}
        canComplete={has('dispatch.complete')}
        canReceiveCash={has('finance.mark_paid')}
      />
      {feed ? <TripFeed nowMs={feed.nowMs} rows={feed.rows} /> : null}
      {overtime ? <OvertimeReport day={overtime.day} rows={overtime.rows} /> : null}
      {stats ? <WaiveStats {...stats} /> : null}
    </div>
  )
}
