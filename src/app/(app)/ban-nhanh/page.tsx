import { GpsMap } from '@/features/fleet'
import { getFleet } from '@/features/fleet/server'
import { getQuickSaleData, QuickSaleLists, QuickSell } from '@/features/sales'
import { requireView } from '@/features/shell'

export default async function BanNhanhPage() {
  const access = await requireView('quick')
  const canGps = access.permissions.includes('fleet.gps')
  const [data, fleet] = await Promise.all([getQuickSaleData(), canGps ? getFleet() : Promise.resolve(null)])
  return (
    <div className="space-y-4">
      <div className="grid grid-cols-1 lg:grid-cols-5 gap-4">
        <div className="lg:col-span-3">
          <QuickSell data={data} canLookupLeads={access.permissions.includes('lead.lookup')} />
        </div>
        <div className="lg:col-span-2">
          <QuickSaleLists data={data} />
        </div>
      </div>
      {canGps && (
        <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-hidden">
          <GpsMap cars={fleet?.cars ?? []} className="h-[320px]" />
        </div>
      )}
    </div>
  )
}
