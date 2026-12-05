import { CommissionScreen } from '@/features/commission'
import { getCtvReport } from '@/features/commission/server'
import { requireView } from '@/features/shell'
import { todayVn } from '@/shared/lib/today-vn'

export default async function CtvPage({
  searchParams,
}: {
  searchParams: Promise<{ from?: string; to?: string }>
}) {
  const access = await requireView('marketing')
  const { from, to } = await searchParams
  const report = await getCtvReport(from, to)
  if (!report) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được báo cáo CTV. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <CommissionScreen
      report={report}
      today={todayVn()}
      canExport={access.permissions.includes('report.export')}
    />
  )
}
