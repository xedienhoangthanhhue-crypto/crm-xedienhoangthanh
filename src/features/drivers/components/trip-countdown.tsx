import { formatVnd } from '@/shared/lib/format-vnd'
import { countdownText, lateMinutes } from '../domain/driver'

type Props = {
  seconds: number
  className: string
  /** Tiền bù giờ tạm tính theo bảng giá; không truyền, null hoặc 0 (còn trong mức miễn phí) = không hiện tiền. */
  fee?: number | null
}

/** Đồng hồ đếm ngược phút:giây của chuyến. Quá giờ thì ghi thêm số phút tính trễ, để lái xe tra đúng bảng giá bù giờ. */
export function TripCountdown({ seconds, className, fee = null }: Props) {
  const late = lateMinutes(seconds)
  return (
    <div className={late > 0 ? 'text-rose-700' : 'text-blue-700'}>
      {/* giây lúc máy chủ dựng trang và lúc máy khách mở có thể lệch 1 */}
      <div className={`font-extrabold tabular-nums ${className}`} suppressHydrationWarning>
        ⏱️ {countdownText(seconds)}
      </div>
      {late > 0 && <div className="text-lg font-bold">Khách đã trễ giờ {late} phút</div>}
      {fee !== null && fee > 0 && (
        <div className="text-2xl font-extrabold">Bù giờ tạm tính: {formatVnd(fee)}</div>
      )}
    </div>
  )
}
