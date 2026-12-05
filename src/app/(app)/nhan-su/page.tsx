import { HrScreen } from '@/features/hr'
import { getAttendance, getPricing, getStaff } from '@/features/hr/server'
import { requireView } from '@/features/shell'

export default async function NhanSuPage({ searchParams }: { searchParams: Promise<{ day?: string }> }) {
  const access = await requireView('hr')
  const has = (k: string) => access.permissions.includes(k)
  const { day } = await searchParams
  const [staff, pricing, attendance] = await Promise.all([
    has('hr.view') ? getStaff() : null,
    has('hr.view') || has('pricing.edit') ? getPricing() : null,
    has('hr.attendance_view') ? getAttendance(day) : null,
  ])
  if (!staff && !pricing && !attendance) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được dữ liệu. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <HrScreen
      staff={staff}
      pricing={pricing}
      attendance={attendance}
      canEdit={has('hr.edit')}
      canCode={has('hr.activate_code')}
      canPrice={has('pricing.edit')}
      canSettings={has('settings.general')}
    />
  )
}
