'use client'

import { useEffect, useState } from 'react'
import type { GpsPayload } from '../domain/fleet'

/** Lấy vị trí xe từ `/api/gps`: ngay khi mở, rồi `everyMs`/lần, chỉ khi tab đang hiện. Lỗi thì giữ vị trí cũ + câu lỗi. */
export function useGps(
  everyMs: number,
  enabled = true,
): { gps: GpsPayload | null; error: string; now: number } {
  const [gps, setGps] = useState<GpsPayload | null>(null)
  const [error, setError] = useState('')
  const [now, setNow] = useState(() => Date.now())
  useEffect(() => {
    if (!enabled) return
    let stop = false
    async function pull() {
      if (document.visibilityState === 'hidden') return
      try {
        const r = await fetch('/api/gps', { cache: 'no-store' })
        const j = (await r.json()) as GpsPayload | { error: string }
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
  }, [everyMs, enabled])
  return { gps, error, now }
}
