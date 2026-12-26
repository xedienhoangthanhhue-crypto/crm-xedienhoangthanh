import { sinvoiceConfigured } from '@/features/einvoice/server'
import { GpsMap } from '@/features/fleet'
import { getFleet } from '@/features/fleet/server'
import { getLeadEntry } from '@/features/leads/server'
import { getQuickSaleData, QuickSaleLists, QuickSell } from '@/features/sales'
import { requireView } from '@/features/shell'
import { getWaitEntry } from '@/features/waitlist/server'

export default async function BanNhanhPage({
  searchParams,
}: {
  searchParams: Promise<{ cho?: string; ctv?: string }>
}) {
  const { cho, ctv } = await searchParams
  const access = await requireView('quick')
  const canGps = access.permissions.includes('fleet.gps')
  const [data, fleet, waitEntry, leadEntry] = await Promise.all([
    getQuickSaleData(),
    canGps ? getFleet() : Promise.resolve(null),
    access.permissions.includes('waitlist.manage') ? getWaitEntry(cho) : Promise.resolve(null),
    getLeadEntry(ctv),
  ])
  return (
    <div className="space-y-4">
      <div className="grid grid-cols-1 lg:grid-cols-5 gap-4">
        <div className="lg:col-span-3">
          <QuickSell
            data={data}
            canLookupLeads={access.permissions.includes('lead.lookup')}
            waitEntry={waitEntry}
            leadEntry={waitEntry ? null : leadEntry}
            leadGone={!!ctv && !leadEntry}
            invoiceLinked={sinvoiceConfigured()}
            canCollect={access.permissions.includes('finance.mark_paid')}
            canAskWaive={access.permissions.includes('dispatch.overtime_request')}
          />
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
