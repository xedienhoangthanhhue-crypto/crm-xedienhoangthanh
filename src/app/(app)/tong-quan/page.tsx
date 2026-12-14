import { CounterReportScreen, ReportsScreen } from '@/features/reports'
import { getCounterReport, getDashboard, getReport } from '@/features/reports/server'
import { requireView } from '@/features/shell'
import { todayVn } from '@/shared/lib/today-vn'

const DATE = /^\d{4}-\d{2}-\d{2}$/

export default async function TongQuanPage({
  searchParams,
}: {
  searchParams: Promise<{ tab?: string; day?: string; from?: string; to?: string }>
}) {
  const access = await requireView('dashboard')
  const has = (k: string) => access.permissions.includes(k)
  const sp = await searchParams
  const today = todayVn()
  const canReport = has('report.view')
  const canCounter = has('ticket.view')
  const isReport = sp.tab === 'report' && canReport
  const isCounter = sp.tab === 'counter' && canCounter
  const from = sp.from && DATE.test(sp.from) ? sp.from : `${today.slice(0, 7)}-01`
  const to = sp.to && DATE.test(sp.to) ? sp.to : today
  const todayFrom = sp.from && DATE.test(sp.from) ? sp.from : today
  const todayTo = sp.to && DATE.test(sp.to) ? sp.to : today
  const [dashboard, report, counter] = await Promise.all([
    isReport || isCounter ? null : getDashboard(sp.day),
    isReport ? getReport(from, to) : null,
    isCounter ? getCounterReport(todayFrom, todayTo) : null,
  ])
  if (isCounter) {
    return counter ? (
      <CounterReportScreen
        today={today}
        report={counter}
        canReport={canReport}
        canExport={has('report.counter_export')}
        from={todayFrom}
        to={todayTo}
      />
    ) : (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được báo cáo quầy vé. Kiểm tra kỳ báo cáo (tối đa 3 tháng) rồi thử lại.
      </p>
    )
  }
  if (isReport && !report) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được báo cáo. Kiểm tra kỳ báo cáo rồi thử lại.
      </p>
    )
  }
  return (
    <ReportsScreen
      tab={isReport ? 'report' : 'overview'}
      today={today}
      dashboard={dashboard}
      report={report}
      canReport={canReport}
      canCounter={canCounter}
      canExport={has('report.export')}
      from={from}
      to={to}
    />
  )
}
