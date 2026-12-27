import type { DropoffShot } from './use-dropoff'

type Props = {
  sending: boolean
  unsent: { shot: DropoffShot; error: string } | null
  onResend: (shot: DropoffShot) => void
}

/** Báo rõ ảnh trả khách đang gửi hay CHƯA gửi được: chuyến chỉ đóng khi máy chủ đã nhận. */
export function DropoffStatus({ sending, unsent, onResend }: Props) {
  if (sending) {
    return (
      <div role="status" className="rounded-2xl border-2 border-amber-400 bg-amber-50 p-4 text-center">
        <div className="text-xl font-extrabold text-amber-900">⏳ Đang gửi ảnh trả khách…</div>
        <div className="mt-1 text-sm font-semibold text-amber-900">
          Giữ nguyên màn hình này, đừng tắt máy tới khi báo “Đã trả khách”.
        </div>
      </div>
    )
  }
  if (!unsent) return null
  return (
    <div role="alert" className="space-y-3 rounded-2xl border-2 border-rose-500 bg-rose-50 p-4 text-center">
      <div className="text-xl font-extrabold text-rose-700">CHƯA GỬI ĐƯỢC, CHUYẾN VẪN ĐANG TÍNH GIỜ</div>
      <div className="text-sm font-semibold text-rose-900">{unsent.error}</div>
      <button
        type="button"
        onClick={() => onResend(unsent.shot)}
        className="w-full rounded-2xl bg-rose-600 py-5 text-xl font-extrabold text-white shadow-md"
      >
        🔁 GỬI LẠI ẢNH VỪA CHỤP
      </button>
    </div>
  )
}
