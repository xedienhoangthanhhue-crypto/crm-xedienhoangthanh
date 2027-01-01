import 'server-only'
import { getTicketInvoice } from '@/features/einvoice/server'
import { createClient } from '@/lib/supabase/server'
import {
  driverNames,
  type GalleryItem,
  isPhotoPath,
  type OrderItem,
  type OrderOvertime,
  photoUrls,
  punctuality,
  splitPhotos,
} from '../domain/ticketing'
import { galleryPayload, type ListQuery, listQuery, mapGallery, mapOrders } from '../schemas'

const BUCKET = 'tra-khach'
const MAX_GALLERY = 60
/** Tra số hóa đơn bù giờ cho tối đa chừng này đơn mỗi lần tải; đơn cũ hơn vẫn in được, số nằm trên vé in ra. */
const MAX_OT_INVOICE = 30

type OvertimeRow = {
  code: string
  overtime_min: number | null
  overtime_amount: number
  ot_received_at: string | null
  ot_method: string | null
}

/** Tiền bù giờ của các đơn trong danh sách (đọc theo RLS của người xem). Không đọc được → danh sách vẫn hiện như cũ. */
async function overtimeInfo(codes: string[]): Promise<Map<string, OrderOvertime>> {
  if (codes.length === 0) return new Map()
  const supabase = await createClient()
  const { data } = await supabase
    .from('orders')
    .select('code,overtime_min,overtime_amount,ot_received_at,ot_method')
    .in('code', codes)
    .gt('overtime_amount', 0)
    .order('created_at', { ascending: false })
  const rows = (data ?? []) as OvertimeRow[]
  const collected = rows.filter((r) => r.ot_received_at !== null).slice(0, MAX_OT_INVOICE)
  const numbers = new Map(
    await Promise.all(
      collected.map(
        async (r) => [r.code, (await getTicketInvoice(r.code, 'bu_gio'))?.invoiceNo ?? ''] as const,
      ),
    ),
  )
  return new Map(
    rows.map((r) => [
      r.code,
      {
        minutes: r.overtime_min ?? 0,
        amount: r.overtime_amount,
        collected: r.ot_received_at !== null,
        method: r.ot_method ?? '',
        invoiceNo: numbers.get(r.code) ?? '',
      },
    ]),
  )
}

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
  const rows = mapOrders(data)
  if (!rows) return null
  const ot = await overtimeInfo(rows.map((r) => r.code))
  return rows.map((r) => ({ ...r, overtime: ot.get(r.code) ?? null }))
}

/** Tải một ảnh từ kho riêng tư bằng phiên của người xem (RLS kho quyết định). Không được xem / không có → null. */
export async function downloadPhoto(path: string): Promise<Blob | null> {
  if (!isPhotoPath(path)) return null
  const supabase = await createClient()
  const { data } = await supabase.storage.from(BUCKET).download(path)
  return data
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
  const info = await tripInfo(rows.map((r) => r.code))
  return {
    day: p.data.day,
    rows: rows.map(({ rawPhotos, rawPickup, ...r }) => ({
      ...r,
      photos: photoUrls(rawPhotos),
      pickupPhotos: photoUrls(rawPickup),
      ...(info.get(r.code) ?? NO_INFO),
    })),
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
