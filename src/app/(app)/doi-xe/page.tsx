import { FleetScreen } from '@/features/fleet'
import { getFleet } from '@/features/fleet/server'
import { requireView } from '@/features/shell'

export default async function DoiXePage() {
  const access = await requireView('fleet')
  const has = (k: string) => access.permissions.includes(k)
  const fleet = await getFleet()
  if (!fleet) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được danh sách đội xe. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <FleetScreen
      cars={fleet.cars}
      drivers={fleet.drivers}
      canEdit={has('fleet.edit')}
      canSetStatus={has('fleet.edit') || has('dispatch.assign')}
      canGps={has('fleet.gps')}
    />
  )
}
