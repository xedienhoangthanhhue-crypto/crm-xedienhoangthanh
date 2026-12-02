import { LeadForm, LeadList } from '@/features/leads'
import { getLeadPageData } from '@/features/leads/server'
import { requireView } from '@/features/shell'

export default async function KhachCtvPage() {
  const access = await requireView('ctv-khach')
  if (!access.permissions.includes('lead.create')) {
    return (
      <section className="bg-white rounded-xl border border-slate-200 p-6 text-sm text-slate-600">
        Quầy tra khách CTV giữ chỗ ngay trong màn <b>Bán nhanh</b>: gõ 3 số cuối SĐT ở ô “Khách CTV”.
      </section>
    )
  }
  const { routes, leads } = await getLeadPageData()
  return (
    <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 max-w-4xl">
      <LeadForm routes={routes} />
      <LeadList leads={leads} />
    </div>
  )
}
