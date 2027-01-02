import Link from 'next/link'
import { DriverScreen, SwRegister } from '@/features/drivers'
import {
  getCarChoices,
  getCarReturning,
  getDriverExtras,
  getDriverHome,
  getGroupPanel,
  getNeedCheckin,
  getOvertimeDue,
  getOvertimeRates,
  getWaitingTickets,
} from '@/features/drivers/server'
import { GpsArrival } from '@/features/fleet'
import { getMyAttendance } from '@/features/hr/server'
import { requireView } from '@/features/shell'
import { todayVn } from '@/shared/lib/today-vn'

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
  const [extras, overtime, rates, waitingTickets, mine, needCheckin, groupPanel, carReturning, cars] =
    await Promise.all([
      getDriverExtras(has('queue.self')),
      getOvertimeDue(has('queue.self')),
      getOvertimeRates(),
      getWaitingTickets(has('queue.self')),
      getMyAttendance(),
      getNeedCheckin(),
      getGroupPanel(has('queue.self')),
      has('queue.self') ? getCarReturning(home.me?.carCode ?? null) : Promise.resolve(false),
      getCarChoices(has('queue.self'), home),
    ])
  return (
    <>
      <SwRegister />
      {/* người có fleet.gps đã được khung chung của trang canh hết mọi xe */}
      {carReturning && home.me?.carCode && !has('fleet.gps') ? <GpsArrival myCar={home.me.carCode} /> : null}
      <Link
        href="/lai-xe/giam-sat"
        className="block text-center rounded-2xl bg-slate-800 text-white font-bold py-3 mb-3"
      >
        👀 Xem xe đang chạy, xe về bãi & chuyến trong ngày
      </Link>
      <DriverScreen
        home={home}
        cars={cars}
        checkedIn={mine?.lastKind === 'vao' || !needCheckin}
        lastCheckin={{ kind: mine?.lastKind ?? null, at: mine?.lastAt ?? null }}
        skipLocation={mine?.skipLocation ?? false}
        greet={{
          fullName: access.full_name,
          gender: mine?.gender ?? null,
          today: todayVn(),
        }}
        canSelf={has('queue.self')}
        canConfirm={has('queue.confirm_swap')}
        canFixCar={has('fleet.edit')}
        events={extras.events}
        roster={extras.roster}
        routes={extras.routes}
        overtime={overtime}
        rates={rates}
        waitingTickets={waitingTickets}
        groupPanel={groupPanel}
        carReturning={carReturning}
      />
    </>
  )
}
