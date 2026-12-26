import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { ArrivedCar, CarWhere } from '@/shared/lib/car-where'
import { arrivedCars } from '../domain/places'

/** Xe còn nhãn "Đang về bãi" mà GPS thấy đã đứng ở bãi Thái Hòa. Chỉ đọc; ghi bằng `gpsArrivedAction`. */
export async function getArrived(cars: readonly CarWhere[]): Promise<ArrivedCar[]> {
  const supabase = await createClient()
  const { data } = await supabase
    .from('vehicles')
    .select('code, updated_at')
    .eq('status', 'Sẵn sàng')
    .like('location', 'Đang về bãi%')
  const returning = (data ?? []).map((v) => ({
    code: String(v.code),
    sinceMs: Date.parse(String(v.updated_at)),
  }))
  return arrivedCars(returning, cars)
}
