import { DispatchScreen } from '@/features/dispatch'
import { getDispatchBoard, getRoadCash } from '@/features/dispatch/server'
import { requireView } from '@/features/shell'

export default async function DieuXePage() {
  const access = await requireView('dispatch')
  const has = (k: string) => access.permissions.includes(k)
  const [board, roadCash] = await Promise.all([
    getDispatchBoard(),
    has('finance.mark_paid') ? getRoadCash() : Promise.resolve([]),
  ])
  if (!board) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được bảng điều xe. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <DispatchScreen
      board={board}
      roadCash={roadCash}
      canAssign={has('dispatch.assign')}
      canComplete={has('dispatch.complete')}
      canReceiveCash={has('finance.mark_paid')}
    />
  )
}
