import { sinvoiceConfigured } from '@/features/einvoice/server'
import { getQuickSaleData, QuickSell, SALE_SOURCES } from '@/features/sales'
import { requireView } from '@/features/shell'
import { OrdersPanel, PhotoGallery } from '@/features/ticketing'
import { getGallery, getOrders, parseOrdersQuery } from '@/features/ticketing/server'

type Search = { filter?: string; day?: string; source?: string; ctv?: string; anh?: string }

export default async function BanVePage({ searchParams }: { searchParams: Promise<Search> }) {
  const sp = await searchParams
  const access = await requireView('ticketing')
  const has = (k: string) => access.permissions.includes(k)
  const query = parseOrdersQuery(sp)
  const canSell = has('ticket.sell')
  const [orders, gallery, sale] = await Promise.all([
    getOrders(query),
    getGallery(sp.anh),
    canSell ? getQuickSaleData() : Promise.resolve(null),
  ])
  if (!orders) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được danh sách đơn. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <div className="space-y-6">
      <OrdersPanel
        orders={orders}
        filter={query.filter}
        day={query.day ?? ''}
        source={query.source ?? ''}
        ctv={query.ctv ?? ''}
        sources={SALE_SOURCES.map((s) => ({ value: s.value, label: s.label }))}
        ctvs={sale?.ctvs ?? []}
        canCancel={has('ticket.cancel')}
        canChange={has('ticket.change')}
        canReceiveCash={has('finance.mark_paid')}
        routes={(sale?.routes ?? []).map((r) => ({
          code: r.code,
          name: r.name,
          price: r.price,
          durationMin: r.durationMin,
        }))}
        canSell={canSell}
        sellForm={
          sale ? (
            <QuickSell
              data={sale}
              canLookupLeads={has('lead.lookup')}
              invoiceLinked={sinvoiceConfigured()}
              canCollect={has('finance.mark_paid')}
            />
          ) : null
        }
      />
      {gallery ? <PhotoGallery day={gallery.day} rows={gallery.rows} /> : null}
    </div>
  )
}
