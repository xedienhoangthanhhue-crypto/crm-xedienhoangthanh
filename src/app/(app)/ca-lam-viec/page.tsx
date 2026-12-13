import { requireView } from '@/features/shell'
import { ShiftScreen } from '@/features/shift'
import { getShiftBoard } from '@/features/shift/server'

export default async function CaLamViecPage({ searchParams }: { searchParams: Promise<{ ngay?: string }> }) {
  await requireView('shift')
  const { ngay } = await searchParams
  const board = await getShiftBoard(ngay)
  if (!board) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được ca làm việc. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return <ShiftScreen board={board} />
}
