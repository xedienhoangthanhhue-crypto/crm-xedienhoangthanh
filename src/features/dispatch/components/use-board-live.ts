'use client'

import { useEffect, useRef, useState } from 'react'
import { useLiveRefresh } from '@/shared/lib/live-refresh'

/** Giờ hiện tại đã bù lệch với đồng hồ máy chủ. */
export function useNow(serverNowMs: number, everyMs = 15000): number {
  const offset = useRef(serverNowMs - Date.now())
  const [now, setNow] = useState(() => Date.now() + offset.current)
  useEffect(() => {
    offset.current = serverNowMs - Date.now()
    setNow(Date.now() + offset.current)
    const id = setInterval(() => setNow(Date.now() + offset.current), everyMs)
    return () => clearInterval(id)
  }, [serverNowMs, everyMs])
  return now
}

/** Tải lại dữ liệu trang mỗi `everyMs` khi tab đang hiện và còn mạng (xe về / đơn mới từ máy khác). */
export function useAutoRefresh(everyMs = 15000) {
  useLiveRefresh(everyMs)
}
