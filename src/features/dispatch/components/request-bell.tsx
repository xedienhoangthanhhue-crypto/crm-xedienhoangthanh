'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { useEffect, useRef, useState } from 'react'
import { safeAction } from '@/shared/errors'
import { canRefresh } from '@/shared/lib/live-refresh'
import { useToast } from '@/shared/ui/toast'
import { countRequestsAction } from '../actions'

const EVERY_MS = 20_000

/**
 * Nút báo trên đầu mọi trang cho người có quyền trả lời: "🙋 1 yêu cầu". Hỏi lại máy chủ mỗi 20 giây và ngay khi mở
 * lại app; có yêu cầu mới thì báo + rung, trang đang xem tự tải lại. Không có yêu cầu thì không hiện gì.
 */
export function RequestBell({ count: initial }: { count: number }) {
  const router = useRouter()
  const toast = useToast()
  const [count, setCount] = useState(initial)
  const seen = useRef(initial)

  // Trang vừa tải lại (vd vừa trả lời xong): theo số mới của máy chủ
  useEffect(() => {
    setCount(initial)
    seen.current = initial
  }, [initial])

  useEffect(() => {
    let asking = false
    async function check() {
      if (asking || !canRefresh()) return
      asking = true
      const res = await safeAction(countRequestsAction())
      asking = false
      if (!res.ok || res.data.count === seen.current) return
      if (res.data.count > seen.current) {
        toast('🙋 Quầy vừa gửi yêu cầu hủy bù giờ', 'warning')
        if ('vibrate' in navigator) navigator.vibrate?.([200, 100, 200])
      }
      seen.current = res.data.count
      setCount(res.data.count)
      router.refresh()
    }
    const id = setInterval(check, EVERY_MS)
    document.addEventListener('visibilitychange', check)
    return () => {
      clearInterval(id)
      document.removeEventListener('visibilitychange', check)
    }
  }, [router, toast])

  if (count === 0) return null
  return (
    <Link
      href="/yeu-cau-nhan-vien"
      className="flex items-center gap-1.5 min-h-11 sm:min-h-0 px-3 sm:py-1.5 rounded-lg bg-rose-600 text-white text-xs font-bold whitespace-nowrap hover:bg-rose-700"
    >
      <span aria-hidden="true">🙋</span>
      {count} yêu cầu
    </Link>
  )
}
