import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { type PublicOvertime, type PublicTrip, publicOvertime } from '../domain/dispatch'

const NOTE: Record<PublicOvertime['state'], string> = {
  khong_thu: 'Trong mức cho phép, không thu thêm.',
  tam_tinh: 'Tạm tính tới lúc này. Trả tại quầy vé, nhớ nhận vé bù giờ.',
  can_tra: 'Trả tại quầy vé, nhớ nhận vé bù giờ.',
  da_thu: 'Đã thu. Cảm ơn quý khách!',
  dang_xet: 'Điều hành đang xét miễn khoản này.',
  duoc_mien: 'Phí quá giờ đã được miễn.',
}

function OvertimeBox({ o }: { o: PublicOvertime }) {
  const free = o.state === 'khong_thu'
  // xe còn chạy thì chưa hứa "không thu": đi thêm nữa có thể sang mức tính phí
  const note = free && o.live ? 'Trong mức cho phép, chưa tính thêm phí.' : NOTE[o.state]
  return (
    <div
      className={`rounded-xl p-3 border space-y-1.5 ${free ? 'bg-emerald-50 border-emerald-300 text-emerald-900' : 'bg-amber-50 border-amber-300 text-amber-900'}`}
    >
      <div className="font-extrabold">
        {o.live ? 'Chuyến đang đi quá giờ' : 'Chuyến đi quá giờ'} {o.minutes} phút.
      </div>
      {o.amount > 0 && (
        <div className="flex items-end justify-between gap-3 border-t border-amber-300 pt-1.5">
          <span>
            Phí quá giờ{o.level ? ' theo bảng giá' : ''}
            {o.level && <span className="block font-semibold">({o.level})</span>}
          </span>
          <b className="text-xl leading-none whitespace-nowrap">{formatVnd(o.amount)}</b>
        </div>
      )}
      <div className={free ? 'font-semibold' : 'text-xs'}>{note}</div>
    </div>
  )
}

/**
 * Trang khách quét QR trên vé: giờ đón, giờ trả, số xe, tên và SĐT lái xe (nhân viên); không có tên, SĐT khách.
 * Chủ chốt 25/12/2026: đi quá giờ thì hiện số phút và phí theo bảng giá (thay quyết định 21/12 chỉ hiện số phút);
 * vẫn trả tại quầy vé, không có mã QR trả tiền.
 */
export function PublicTripView({ trip }: { trip: PublicTrip }) {
  const back = trip.dropoffAt ?? trip.endedAt
  const done = trip.status === 'Hoàn tất'
  const cancelled = trip.status === 'Hủy'
  const over = publicOvertime(trip)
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
        ) : over ? (
          <OvertimeBox o={over} />
        ) : done ? (
          <div className="rounded-xl p-3 bg-emerald-50 border border-emerald-300 text-emerald-900 font-bold">
            Đúng giờ.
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
