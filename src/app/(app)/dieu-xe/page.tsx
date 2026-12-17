import { DispatchScreen, OvertimeReport, TripFeed, WaivePendingPanel, WaiveStats } from '@/features/dispatch'
import {
  getDispatchBoard,
  getOvertimeReport,
  getRoadCash,
  getTripFeed,
  getWaiveCandidates,
  getWaivePending,
  getWaiveStats,
} from '@/features/dispatch/server'
import { requireView } from '@/features/shell'

export default async function DieuXePage({ searchParams }: { searchParams: Promise<{ ngay?: string }> }) {
  const { ngay } = await searchParams
  const access = await requireView('dispatch')
  const has = (k: string) => access.permissions.includes(k)
  const canRequestWaive = has('dispatch.overtime_request') || has('dispatch.overtime_waive')
  const [board, roadCash, overtime, feed, stats, waivePending, waiveCandidates] = await Promise.all([
    getDispatchBoard(),
    has('finance.mark_paid') ? getRoadCash() : Promise.resolve([]),
    getOvertimeReport(ngay),
    getTripFeed(ngay),
    has('report.view') ? getWaiveStats() : Promise.resolve(null),
    has('dispatch.overtime_waive') ? getWaivePending() : Promise.resolve([]),
    canRequestWaive ? getWaiveCandidates() : Promise.resolve([]),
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
      <WaivePendingPanel rows={waivePending} watch={has('dispatch.overtime_waive')} />
      <DispatchScreen
        board={board}
        roadCash={roadCash}
        waiveCandidates={waiveCandidates}
        waiveLimit={50000}
        canAssign={has('dispatch.assign')}
        canCancel={has('ticket.cancel')}
        canSell={has('ticket.sell')}
        canComplete={has('dispatch.complete')}
        canReceiveCash={has('finance.mark_paid')}
      />
      {feed ? (
        <TripFeed nowMs={feed.nowMs} rows={feed.rows} canDecide={has('dispatch.overtime_waive')} />
      ) : null}
      {overtime ? <OvertimeReport day={overtime.day} rows={overtime.rows} /> : null}
      {stats ? <WaiveStats {...stats} /> : null}
    </div>
  )
}
