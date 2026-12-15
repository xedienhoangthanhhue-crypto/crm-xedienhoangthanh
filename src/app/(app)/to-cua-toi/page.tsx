import { requireView } from '@/features/shell'
import { ShiftScreen, TeamRevenueSection } from '@/features/shift'
import { getTeamBoard, getTeamRevenue } from '@/features/shift/server'

export default async function ToCuaToiPage({
  searchParams,
}: {
  searchParams: Promise<{ ngay?: string; tu?: string; den?: string }>
}) {
  const access = await requireView('team')
  const { ngay, tu, den } = await searchParams
  const board = await getTeamBoard(ngay)
  if (!board) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được ca của tổ. Bạn cần được xếp làm tổ trưởng của một tổ. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  const revenue = access.permissions.includes('team.revenue') ? await getTeamRevenue(tu, den) : null
  return (
    <div className="space-y-8">
      <ShiftScreen board={board} basePath="/to-cua-toi" />
      {revenue && <TeamRevenueSection data={revenue} />}
    </div>
  )
}
