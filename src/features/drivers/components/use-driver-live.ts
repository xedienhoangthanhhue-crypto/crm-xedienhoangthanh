'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import { useLiveRefresh } from '@/shared/lib/live-refresh'

/** Giờ hiện tại đã bù lệch với đồng hồ máy chủ, cập nhật mỗi `everyMs`. */
export function useNow(serverNowIso: string, everyMs = 1000): number {
  const offset = useRef(Date.parse(serverNowIso) - Date.now())
  const [now, setNow] = useState(() => Date.now() + offset.current)
  useEffect(() => {
    offset.current = Date.parse(serverNowIso) - Date.now()
    const id = setInterval(() => setNow(Date.now() + offset.current), everyMs)
    return () => clearInterval(id)
  }, [serverNowIso, everyMs])
  return now
}

/**
 * Màn lái xe tự cập nhật: máy chủ phát tín hiệu rỗng khi HÀNG CHỜ đổi (vé mới / vé được nhận / vé hủy —
 * không mã vé, không SĐT), mỗi máy chờ ngẫu nhiên rồi mới tải, tối đa 1 lần / 5 giây; dự phòng 30 giây.
 * Thao tác của chính lái xe đã tự tải lại sau khi máy chủ trả lời nên không cần nghe `driver_status`.
 */
export function useDriverLive() {
  useLiveRefresh(30000, { pulse: true })
}

/** Giữ màn hình sáng khi đang chờ lượt / tới lượt (Wake Lock). Không hỗ trợ thì bỏ qua. */
export function useWakeLock(active: boolean) {
  useEffect(() => {
    if (!active || !('wakeLock' in navigator)) return
    let lock: WakeLockSentinel | null = null
    let cancelled = false
    const acquire = async () => {
      try {
        const l = await navigator.wakeLock.request('screen')
        if (cancelled) void l.release()
        else lock = l
      } catch {
        /* trình duyệt từ chối: bỏ qua */
      }
    }
    void acquire()
    const onVisible = () => {
      if (document.visibilityState === 'visible') void acquire()
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => {
      cancelled = true
      document.removeEventListener('visibilitychange', onVisible)
      void lock?.release()
    }
  }, [active])
}

/**
 * Chuông + rung lặp lại khi tới lượt. Trình duyệt chỉ cho phát âm sau một lần chạm,
 * nên `unlock()` được gọi lúc bấm ĐIỂM DANH LƯỢT.
 */
export function useTurnAlert(active: boolean): () => void {
  const ctx = useRef<AudioContext | null>(null)
  const unlock = useCallback(() => {
    if (!ctx.current && typeof AudioContext !== 'undefined') ctx.current = new AudioContext()
    void ctx.current?.resume()
  }, [])
  useEffect(() => {
    if (!active) return
    const chime = () => {
      const c = ctx.current
      if (c) {
        for (const [i, f] of [880, 1175].entries()) {
          const o = c.createOscillator()
          const g = c.createGain()
          o.frequency.value = f
          g.gain.setValueAtTime(0.0001, c.currentTime + i * 0.25)
          g.gain.exponentialRampToValueAtTime(0.4, c.currentTime + i * 0.25 + 0.02)
          g.gain.exponentialRampToValueAtTime(0.0001, c.currentTime + i * 0.25 + 0.22)
          o.connect(g).connect(c.destination)
          o.start(c.currentTime + i * 0.25)
          o.stop(c.currentTime + i * 0.25 + 0.25)
        }
      }
      navigator.vibrate?.([300, 150, 300])
    }
    chime()
    const id = setInterval(chime, 2500)
    return () => clearInterval(id)
  }, [active])
  return unlock
}
