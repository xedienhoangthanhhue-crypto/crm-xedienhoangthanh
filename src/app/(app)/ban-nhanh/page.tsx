import { getQuickSaleData, QuickSaleLists, QuickSell } from '@/features/sales'
import { requireView } from '@/features/shell'

export default async function BanNhanhPage() {
  await requireView('quick')
  const data = await getQuickSaleData()
  return (
    <div className="grid grid-cols-1 lg:grid-cols-5 gap-4">
      <div className="lg:col-span-3">
        <QuickSell data={data} />
      </div>
      <div className="lg:col-span-2">
        <QuickSaleLists data={data} />
      </div>
    </div>
  )
}
