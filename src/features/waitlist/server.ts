import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { WaitData } from './domain/waitlist'
import { entrySchema, idSchema, listSchema, type WaitEntry } from './schemas'

const EMPTY: WaitData = { now: new Date().toISOString(), freeCars: 0, ready: 0, rows: [] }

export async function getWaitlist(): Promise<WaitData> {
  const supabase = await createClient()
  const { data } = await supabase.rpc('waitlist_list')
  const p = listSchema.safeParse(data)
  if (!p.success) return EMPTY
  return {
    now: p.data.now,
    freeCars: p.data.free_cars,
    ready: p.data.ready,
    rows: p.data.rows.map((r) => ({
      id: r.id,
      seq: r.seq,
      name: r.name ?? '',
      phone: r.phone,
      guests: r.guests,
      vehicles: r.vehicles,
      status: r.status,
      createdAt: r.created_at,
      calledAt: r.called_at,
      holdUntil: r.hold_until,
      note: r.note ?? '',
      isForeign: r.is_foreign,
      routeName: r.route_name ?? '',
      ctvName: r.ctv_name ?? '',
      groupId: r.group_id ?? null,
      groupSeq: r.group_seq ?? 1,
      groupSize: r.group_size ?? 1,
    })),
  }
}

/** Một dòng chờ để Bán nhanh điền sẵn (SĐT che). Không có / hết hạn → null. */
export async function getWaitEntry(id: string | undefined): Promise<WaitEntry | null> {
  if (!id || !idSchema.safeParse(id).success) return null
  const supabase = await createClient()
  const { data } = await supabase.rpc('waitlist_get', { p_id: id })
  const p = entrySchema.safeParse(data)
  return p.success
    ? {
        id: p.data.id,
        seq: p.data.seq,
        name: p.data.name ?? '',
        phone: p.data.phone,
        guests: p.data.guests,
        routeCode: p.data.route_code ?? '',
        ctvName: p.data.ctv_name ?? '',
      }
    : null
}
