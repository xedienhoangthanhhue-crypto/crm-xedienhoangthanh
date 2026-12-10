'use client'

import { useRouter } from 'next/navigation'
import { useEffect } from 'react'
import { createClient } from '@/lib/supabase/browser'
import { nextRefreshDelay } from './refresh-delay'

/** Chỉ tải lại khi màn hình đang mở và máy còn mạng — mất mạng mà tải lại sẽ văng màn hình lỗi. */
export function canRefresh(): boolean {
  return document.visibilityState === 'visible' && navigator.onLine !== false
}

/**
 * Tự tải lại dữ liệu trang, an toàn cho giờ cao điểm (báo cáo test 1000 vé, 10/12/2026):
 * - định kỳ mỗi `everyMs`, cộng lệch ngẫu nhiên để 25–30 máy không gọi máy chủ cùng một lúc;
 * - `pulse`: nghe tín hiệu rỗng "hàng chờ vừa đổi" từ máy chủ, chờ ngẫu nhiên 0,5–3 giây rồi mới tải;
 * - mỗi máy tải tối đa 1 lần / 5 giây; tab ẩn hoặc mất mạng thì bỏ qua, có mạng / mở lại tab thì tải bù.
 */
export function useLiveRefresh(everyMs: number, opts: { pulse?: boolean } = {}) {
  const router = useRouter()
  const pulse = opts.pulse ?? false
  useEffect(() => {
    let last = Date.now()
    let timer: ReturnType<typeof setTimeout> | undefined
    const run = () => {
      timer = undefined
      if (!canRefresh()) return
      last = Date.now()
      router.refresh()
    }
    const request = (min: number, max: number) => {
      if (timer) return
      timer = setTimeout(run, nextRefreshDelay(Date.now(), last, min, max))
    }
    const poll = setInterval(() => request(0, 3000), everyMs)
    const onBack = () => {
      if (canRefresh()) request(300, 1500)
    }
    document.addEventListener('visibilitychange', onBack)
    window.addEventListener('online', onBack)

    const supabase = pulse ? createClient() : null
    const channel = supabase
      ?.channel('orders-pulse')
      .on('broadcast', { event: 'changed' }, () => request(500, 3000))
      .subscribe()

    return () => {
      clearTimeout(timer)
      clearInterval(poll)
      document.removeEventListener('visibilitychange', onBack)
      window.removeEventListener('online', onBack)
      if (supabase && channel) void supabase.removeChannel(channel)
    }
  }, [router, everyMs, pulse])
}
