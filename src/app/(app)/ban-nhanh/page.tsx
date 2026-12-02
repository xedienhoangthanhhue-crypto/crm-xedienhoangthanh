import { getQuickSaleData, QuickSaleLists, QuickSell } from '@/features/sales'
import { requireView } from '@/features/shell'

export default async function BanNhanhPage() {
  const access = await requireView('quick')
  const data = await getQuickSaleData()
  return (
    <div className="grid grid-cols-1 lg:grid-cols-5 gap-4">
      <div className="lg:col-span-3">
        <QuickSell data={data} canLookupLeads={access.permissions.includes('lead.lookup')} />
      </div>
      <div className="lg:col-span-2">
        <QuickSaleLists data={data} />
      </div>
    </div>
  )
}
