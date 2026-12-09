import { DriverScreen, SwRegister } from '@/features/drivers'
import { getDriverExtras, getDriverHome, getLocationCheck, getOvertimeDue } from '@/features/drivers/server'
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
  const [extras, locationCheck, overtime] = await Promise.all([
    getDriverExtras(has('queue.self')),
    getLocationCheck(),
    getOvertimeDue(has('queue.self')),
  ])
  return (
    <>
      <SwRegister />
      <DriverScreen
        home={home}
        canSelf={has('queue.self')}
        canReorder={has('queue.reorder')}
        canPassOther={has('queue.pass_other')}
        canConfirm={has('queue.confirm_swap')}
        canFixCar={has('fleet.edit')}
        locationCheck={locationCheck}
        events={extras.events}
        roster={extras.roster}
        routes={extras.routes}
        overtime={overtime}
      />
    </>
  )
}
