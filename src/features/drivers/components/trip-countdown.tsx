import { countdownText, lateMinutes } from '../domain/driver'

/** Đồng hồ đếm ngược phút:giây của chuyến. Quá giờ thì ghi thêm số phút tính trễ, để lái xe tra đúng bảng giá bù giờ. */
export function TripCountdown({ seconds, className }: { seconds: number; className: string }) {
  const late = lateMinutes(seconds)
  return (
    <div className={late > 0 ? 'text-rose-700' : 'text-blue-700'}>
      {/* giây lúc máy chủ dựng trang và lúc máy khách mở có thể lệch 1 */}
      <div className={`font-extrabold tabular-nums ${className}`} suppressHydrationWarning>
        ⏱️ {countdownText(seconds)}
      </div>
      {late > 0 && <div className="text-sm font-bold">Tính trễ {late} phút</div>}
    </div>
  )
}
