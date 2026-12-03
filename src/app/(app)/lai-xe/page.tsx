import { DriverScreen, SwRegister } from '@/features/drivers'
import { getDriverHome } from '@/features/drivers/server'
import { requireView } from '@/features/shell'

export default async function LaiXePage() {
  const access = await requireView('drivers')
  const home = await getDriverHome()
  if (!home) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được hàng lượt. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  const has = (k: string) => access.permissions.includes(k)
  return (
    <>
      <SwRegister />
      <DriverScreen
        home={home}
        canSelf={has('queue.self')}
        canReorder={has('queue.reorder')}
        canPassOther={has('queue.pass_other')}
      />
    </>
  )
}
