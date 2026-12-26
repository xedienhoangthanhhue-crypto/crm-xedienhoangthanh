import 'server-only'
import { createClient } from '@/lib/supabase/server'
import { driverNames, type GalleryItem, type OrderItem, splitPhotos } from '../domain/ticketing'
import { galleryPayload, type ListQuery, listQuery, mapGallery, mapOrders } from '../schemas'

const BUCKET = 'tra-khach'
const TTL = 300 // giây — link ký ngắn hạn, ảnh trả khách không công khai
const MAX_GALLERY = 60

/** Danh sách đơn qua RPC (SĐT đã che). Lỗi quyền / mạng → null. */
export async function getOrders(query: Partial<ListQuery>): Promise<OrderItem[] | null> {
  const q = listQuery.safeParse(query)
  if (!q.success) return null
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('orders_list', {
    p_filter: q.data.filter,
    ...(q.data.day ? { p_day: q.data.day } : {}),
    ...(q.data.source ? { p_source: q.data.source } : {}),
    ...(q.data.ctv ? { p_ctv: q.data.ctv } : {}),
    ...(q.data.q ? { p_q: q.data.q } : {}),
  })
  if (error) return null
  return mapOrders(data)
}

/** Ký link ngắn hạn cho danh sách đường dẫn ảnh; ảnh nào không ký được thì bỏ. */
export async function signPhotos(paths: string[]): Promise<string[]> {
  if (paths.length === 0) return []
  const supabase = await createClient()
  const { data } = await supabase.storage.from(BUCKET).createSignedUrls(paths, TTL)
  return (data ?? []).flatMap((d) => (d.signedUrl ? [d.signedUrl] : []))
}

type TripInfo = { drivers: string; soldAt: string | null }

/** Tên lái xe + giờ xuất vé theo mã đơn (đọc theo RLS của người xem). Không đọc được → để trống, kho ảnh vẫn hiện. */
async function tripInfo(codes: string[]): Promise<Map<string, TripInfo>> {
  if (codes.length === 0) return new Map()
  const supabase = await createClient()
  const { data } = await supabase.from('orders').select('code,created_at,driver_codes').in('code', codes)
  const orders = (data ?? []) as { code: string; created_at: string; driver_codes: string | null }[]
  const staffCodes = [...new Set(orders.flatMap((o) => splitPhotos(o.driver_codes)))]
  const { data: staff } = staffCodes.length
    ? await supabase.from('staff').select('code,full_name').in('code', staffCodes)
    : { data: [] }
  const names = new Map(
    ((staff ?? []) as { code: string; full_name: string }[]).map((x) => [x.code, x.full_name]),
  )
  return new Map(
    orders.map((o) => [o.code, { drivers: driverNames(o.driver_codes, names), soldAt: o.created_at }]),
  )
}

/** Kho ảnh trả khách theo ngày, bỏ đơn Hủy. */
export async function getGallery(day?: string): Promise<{ day: string; rows: GalleryItem[] } | null> {
  const supabase = await createClient()
  const ok = day && /^\d{4}-\d{2}-\d{2}$/.test(day) ? day : undefined
  const { data, error } = await supabase.rpc('dropoff_gallery', ok ? { p_day: ok } : {})
  if (error) return null
  const p = galleryPayload.safeParse(data)
  if (!p.success) return null
  const rows = mapGallery(p.data.rows).slice(0, MAX_GALLERY)
  const [info, withUrls] = await Promise.all([
    tripInfo(rows.map((r) => r.code)),
    Promise.all(
      rows.map(async ({ rawPhotos, rawPickup, ...r }) => ({
        ...r,
        photos: await signPhotos(rawPhotos),
        pickupPhotos: await signPhotos(rawPickup),
      })),
    ),
  ])
  return {
    day: p.data.day,
    rows: withUrls.map((r) => ({ ...r, ...(info.get(r.code) ?? { drivers: '', soldAt: null }) })),
  }
}

/** Đọc tham số URL của trang Bán vé; sai định dạng thì dùng mặc định. */
export function parseOrdersQuery(sp: {
  filter?: string
  day?: string
  source?: string
  ctv?: string
}): ListQuery {
  const q = listQuery.safeParse({
    filter: sp.filter || undefined,
    day: sp.day || undefined,
    source: sp.source || undefined,
    ctv: sp.ctv || undefined,
  })
  return q.success ? q.data : listQuery.parse({})
}
