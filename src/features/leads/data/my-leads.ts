import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { CtvNotification, LeadRoute, MyLead } from '../domain/lead'
import { myLeadRows, notificationsPayload } from '../schemas'

export async function getLeadPageData(): Promise<{ routes: LeadRoute[]; leads: MyLead[] }> {
  const supabase = await createClient()
  const [routes, leads] = await Promise.all([
    supabase.from('routes').select('code,name,price').eq('active', true).order('code'),
    supabase.rpc('my_leads_today'),
  ])
  const parsed = myLeadRows.safeParse(leads.data ?? [])
  return {
    routes: ((routes.data ?? []) as LeadRoute[]).map((r) => ({ code: r.code, name: r.name, price: r.price })),
    leads: parsed.success
      ? parsed.data.map((l) => ({
          id: l.id,
          createdAt: l.created_at,
          customerName: l.customer_name ?? '',
          phone: l.phone,
          guests: l.guests,
          routeCode: l.route_code ?? '',
          routeName: l.route_name ?? '',
          note: l.note ?? '',
          status: l.status,
          orderCode: l.order_code ?? '',
          vehicles: l.vehicles,
        }))
      : [],
  }
}

/** Thông báo của CTV (khách tới quầy / đã mua vé). Lỗi hoặc không có quyền → rỗng. */
export async function getMyNotifications(): Promise<{ unread: number; rows: CtvNotification[] }> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('my_notifications')
  const p = notificationsPayload.safeParse(data)
  if (error || !p.success) return { unread: 0, rows: [] }
  return {
    unread: p.data.unread,
    rows: p.data.rows.map((r) => ({
      id: r.id,
      kind: r.kind,
      message: r.message,
      orderCode: r.order_code ?? '',
      createdAt: r.created_at,
      read: r.read,
    })),
  }
}
