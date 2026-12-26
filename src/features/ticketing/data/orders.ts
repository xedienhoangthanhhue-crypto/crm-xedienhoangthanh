import 'server-only'
import { createClient } from '@/lib/supabase/server'
import { driverNames, type GalleryItem, type OrderItem, punctuality, splitPhotos } from '../domain/ticketing'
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

type TripInfo = Pick<GalleryItem, 'drivers' | 'soldAt' | 'punctuality'>
const NO_INFO: TripInfo = { drivers: '', soldAt: null, punctuality: null }
type TripRow = {
  code: string
  created_at: string
  driver_codes: string | null
  overtime_min: number | null
  route_code: string
  status: string
}

/** Tên lái xe, giờ xuất vé, đúng giờ / trễ theo mã đơn (đọc theo RLS của người xem). Không đọc được → để trống, kho ảnh vẫn hiện. */
async function tripInfo(codes: string[]): Promise<Map<string, TripInfo>> {
  if (codes.length === 0) return new Map()
  const supabase = await createClient()
  const [ordersRes, routesRes] = await Promise.all([
    supabase
      .from('orders')
      .select('code,created_at,driver_codes,overtime_min,route_code,status')
      .in('code', codes),
    supabase.from('routes').select('code,duration_min,no_overtime'),
  ])
  const orders = (ordersRes.data ?? []) as TripRow[]
  const routes = new Map(
    ((routesRes.data ?? []) as { code: string; duration_min: number | null; no_overtime: boolean }[]).map(
      (r) => [r.code, r],
    ),
  )
  const staffCodes = [...new Set(orders.flatMap((o) => splitPhotos(o.driver_codes)))]
  const { data: staff } = staffCodes.length
    ? await supabase.from('staff').select('code,full_name').in('code', staffCodes)
    : { data: [] }
  const names = new Map(
    ((staff ?? []) as { code: string; full_name: string }[]).map((x) => [x.code, x.full_name]),
  )
  return new Map(
    orders.map((o) => {
      const route = routes.get(o.route_code)
      return [
        o.code,
        {
          drivers: driverNames(o.driver_codes, names),
          soldAt: o.created_at,
          punctuality: route
            ? punctuality({
                status: o.status,
                overtimeMin: o.overtime_min,
                durationMin: route.duration_min,
                noOvertime: route.no_overtime,
              })
            : null,
        },
      ]
    }),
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
    rows: withUrls.map((r) => ({ ...r, ...(info.get(r.code) ?? NO_INFO) })),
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
