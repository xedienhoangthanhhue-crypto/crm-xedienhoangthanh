import { BoardScreen } from '@/features/drivers'
import { getDriverBoard } from '@/features/drivers/server'
import { requireView } from '@/features/shell'

export default async function GiamSatPage() {
  await requireView('drivers')
  const board = await getDriverBoard()
  if (!board) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được bảng xe đang chạy. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return <BoardScreen board={board} />
}
