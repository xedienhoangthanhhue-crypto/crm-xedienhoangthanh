'use client'

import { useEffect } from 'react'

/** Đăng ký service worker (chỉ cache vỏ giao diện) để cài lên màn hình chính điện thoại. */
export function SwRegister() {
  useEffect(() => {
    if ('serviceWorker' in navigator) void navigator.serviceWorker.register('/sw.js').catch(() => undefined)
  }, [])
  return null
}
