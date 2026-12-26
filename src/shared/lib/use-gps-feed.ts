'use client'

import { useEffect, useState } from 'react'

/** Lấy dữ liệu GPS từ `url` (/api/gps hoặc /api/gps/ve-bai): ngay khi mở, rồi `everyMs`/lần, chỉ khi tab đang hiện. Lỗi thì giữ vị trí cũ + câu lỗi. */
export function useGpsFeed<T extends { at: number; stale: boolean }>(
  url: string,
  everyMs: number,
  enabled = true,
): { gps: T | null; error: string; now: number } {
  const [gps, setGps] = useState<T | null>(null)
  const [error, setError] = useState('')
  const [now, setNow] = useState(() => Date.now())
  useEffect(() => {
    if (!enabled) return
    let stop = false
    async function pull() {
      if (document.visibilityState === 'hidden') return
      try {
        const r = await fetch(url, { cache: 'no-store' })
        const j = (await r.json()) as T | { error: string }
        if (stop) return
        if (!r.ok || 'error' in j) {
          setError('error' in j ? j.error : 'GPS đang mất kết nối')
        } else {
          setGps(j)
          setError('')
        }
      } catch {
        if (!stop) setError('GPS đang mất kết nối')
      }
      if (!stop) setNow(Date.now())
    }
    void pull()
    const t = setInterval(pull, everyMs)
    const vis = () => {
      if (document.visibilityState === 'visible') void pull()
    }
    document.addEventListener('visibilitychange', vis)
    return () => {
      stop = true
      clearInterval(t)
      document.removeEventListener('visibilitychange', vis)
    }
  }, [url, everyMs, enabled])
  return { gps, error, now }
}
