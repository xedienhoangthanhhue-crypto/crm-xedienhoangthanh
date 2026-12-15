import { requireView } from '@/features/shell'
import { ShiftScreen } from '@/features/shift'
import { getTeamBoard } from '@/features/shift/server'

export default async function ToCuaToiPage({ searchParams }: { searchParams: Promise<{ ngay?: string }> }) {
  await requireView('team')
  const { ngay } = await searchParams
  const board = await getTeamBoard(ngay)
  if (!board) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được ca của tổ. Bạn cần được xếp làm tổ trưởng của một tổ. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return <ShiftScreen board={board} basePath="/to-cua-toi" />
}
