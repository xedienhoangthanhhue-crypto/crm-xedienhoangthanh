'use client'

import { useEffect, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { customerPhoneAction } from '../actions'

const HIDE_AFTER_MS = 60_000

/**
 * Lái xe xem SĐT khách của chuyến đang giữ, hoặc chuyến vừa xong (2 ngày). Bấm mới lấy (mỗi lần có nhật ký), tự ẩn sau 1 phút.
 * Số chỉ nằm trong state của màn này — không lưu trình duyệt, không đưa vào URL.
 */
export function CustomerPhone({
  dark = false,
  label = '📞 Xem SĐT khách',
}: {
  dark?: boolean
  label?: string
}) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [phone, setPhone] = useState<string | null>(null)

  useEffect(() => {
    if (phone === null) return
    const t = setTimeout(() => setPhone(null), HIDE_AFTER_MS)
    return () => clearTimeout(t)
  }, [phone])

  function show() {
    start(async () => {
      const res = await safeAction(customerPhoneAction())
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      if (!res.data.phone) toast('Khách này không để số điện thoại', 'warning')
      else setPhone(res.data.phone)
    })
  }

  if (phone) {
    return (
      <a
        href={`tel:${phone}`}
        className={`block w-full py-3 rounded-2xl text-center text-xl font-extrabold ${dark ? 'bg-white text-slate-900' : 'bg-blue-100 text-blue-900'}`}
      >
        📞 {phone}
        <span className="block text-[11px] font-semibold opacity-70">Bấm để gọi · tự ẩn sau 1 phút</span>
      </a>
    )
  }
  return (
    <button
      type="button"
      disabled={pending}
      onClick={show}
      className={`w-full py-3 rounded-2xl text-base font-bold border-2 disabled:opacity-60 ${dark ? 'bg-white/70 border-slate-900' : 'bg-white border-blue-300 text-blue-800'}`}
    >
      {label}
    </button>
  )
}
