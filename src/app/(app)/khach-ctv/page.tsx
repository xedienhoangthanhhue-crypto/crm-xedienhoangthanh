import { LeadBoard, LeadForm, LeadList } from '@/features/leads'
import { getLeadPageData } from '@/features/leads/server'
import { requireView } from '@/features/shell'

export default async function KhachCtvPage() {
  const access = await requireView('ctv-khach')
  const perms = access.permissions
  const isCounter =
    perms.includes('lead.lookup') || perms.includes('waitlist.manage') || perms.includes('ticket.sell')
  if (isCounter)
    return (
      <LeadBoard canWaitlist={perms.includes('waitlist.manage')} canSell={perms.includes('ticket.sell')} />
    )
  if (!perms.includes('lead.create')) return null
  const { routes, leads } = await getLeadPageData()
  return (
    <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 max-w-4xl">
      <LeadForm routes={routes} />
      <LeadList leads={leads} />
    </div>
  )
}
