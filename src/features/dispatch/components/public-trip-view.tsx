import { formatTimeDate } from '@/shared/lib/format-datetime'
import type { PublicTrip } from '../domain/dispatch'

/**
 * Trang khách quét QR trên vé: giờ đón, giờ trả, số xe, tên và SĐT lái xe (nhân viên); không có tên, SĐT khách.
 * Chủ chốt 21/12/2026: tạm gác bù giờ; hiện số phút đi quá giờ, KHÔNG hiện tiền, mã QR trả tiền.
 */
export function PublicTripView({ trip }: { trip: PublicTrip }) {
  const back = trip.dropoffAt ?? trip.endedAt
  const done = trip.status === 'Hoàn tất'
  const cancelled = trip.status === 'Hủy'
  const rows: [string, string][] = [
    ['Mã vé', trip.code],
    ['Tuyến', trip.routeName.replace(/\s*\(.*\)\s*$/, '')],
    ['Số khách', `${trip.guests} khách · ${trip.vehicles} xe`],
    ...(trip.vehicleCodes ? ([['Số xe', trip.vehicleCodes]] as [string, string][]) : []),
    ...(trip.driverNames ? ([['Lái xe', trip.driverNames]] as [string, string][]) : []),
    ...(trip.driverPhones ? ([['SĐT lái xe', trip.driverPhones]] as [string, string][]) : []),
    ['Giờ đón', trip.startedAt ? formatTimeDate(trip.startedAt) : 'Chưa xuất phát'],
    ['Giờ trả', back ? formatTimeDate(back) : trip.startedAt ? 'Chuyến đang chạy' : '—'],
    ['Gói', trip.planned ? `${trip.planned} phút` : 'Không tính giờ'],
  ]
  return (
    <main className="min-h-screen bg-slate-100 p-4 flex justify-center">
      <div className="w-full max-w-sm bg-white rounded-2xl shadow border border-slate-200 p-5 space-y-4 text-sm">
        <div className="text-center">
          <div className="font-extrabold text-imperial-800">XE ĐIỆN HOÀNG THÀNH HUẾ</div>
          <div className="text-xs text-slate-500">Tra cứu chuyến đi</div>
        </div>
        <dl className="space-y-1.5">
          {rows.map(([k, v]) => (
            <div key={k} className="flex justify-between gap-3">
              <dt className="text-slate-500">{k}</dt>
              <dd className="font-semibold text-slate-900 text-right">{v}</dd>
            </div>
          ))}
        </dl>
        {cancelled ? (
          <div className="rounded-xl p-3 bg-rose-50 border-2 border-rose-400 text-rose-900">
            <div className="font-extrabold text-base">VÉ ĐÃ HỦY — KHÔNG CÒN GIÁ TRỊ</div>
            <div className="mt-1">Vé này đã được hủy và hoàn tiền. Không dùng để lên xe.</div>
          </div>
        ) : done ? (
          trip.overtimeMin > 0 ? (
            <div className="rounded-xl p-3 border bg-amber-50 border-amber-300 text-amber-900 font-extrabold">
              Chuyến đi quá giờ {trip.overtimeMin} phút.
            </div>
          ) : (
            <div className="rounded-xl p-3 bg-emerald-50 border border-emerald-300 text-emerald-900 font-bold">
              Đúng giờ.
            </div>
          )
        ) : trip.liveOvertimeMin > 0 ? (
          <div className="rounded-xl p-3 border bg-amber-50 border-amber-300 text-amber-900 font-extrabold">
            Chuyến đang đi quá giờ {trip.liveOvertimeMin} phút.
          </div>
        ) : (
          <div className="rounded-xl p-3 bg-blue-50 border border-blue-200 text-blue-900 font-semibold">
            Chuyến chưa kết thúc.{' '}
            {trip.startedAt
              ? `Đã chạy ${trip.elapsedMin} phút${trip.planned ? ` (gói ${trip.planned} phút)` : ''}. `
              : ''}
            Quét lại mã sau khi trả xe để xem kết quả.
          </div>
        )}
        {trip.complaintPhone ? (
          <p className="text-sm text-slate-700">
            Hotline: <b>{trip.complaintPhone}</b>
          </p>
        ) : null}
      </div>
    </main>
  )
}
