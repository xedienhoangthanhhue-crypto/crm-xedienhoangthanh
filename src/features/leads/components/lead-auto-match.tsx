'use client'

import { useEffect, useRef, useState } from 'react'
import { safeAction } from '@/shared/errors'
import { matchLeadPhoneAction } from '../actions'
import type { LeadMatch } from '../domain/lead'

/**
 * Quầy gõ ĐỦ SĐT khách: nếu là khách CTV giữ chỗ hôm nay thì hiện tên CTV ngay, máy chủ tự báo cho CTV.
 * `onMatch` cho màn Bán nhanh gắn CTV vào đơn; màn Hàng chờ chỉ hiện dòng báo.
 */
export function LeadAutoMatch({
  phone,
  onMatch,
}: {
  phone: string
  onMatch?: (m: LeadMatch | null) => void
}) {
  const [m, setM] = useState<LeadMatch | null>(null)
  const seq = useRef(0)
  const cb = useRef(onMatch)
  cb.current = onMatch

  useEffect(() => {
    const digits = phone.replace(/\D/g, '')
    if (digits.length < 10) {
      setM(null)
      cb.current?.(null)
      return
    }
    const id = ++seq.current
    const t = setTimeout(async () => {
      const res = await safeAction(matchLeadPhoneAction(phone))
      if (id !== seq.current) return
      const next = res.ok ? res.data : null
      setM(next)
      cb.current?.(next)
    }, 500)
    return () => clearTimeout(t)
  }, [phone])

  if (!m) return null
  return (
    <div
      role="status"
      className="mt-2 rounded-lg border-2 border-emerald-500 bg-emerald-50 p-2.5 text-sm text-emerald-900"
    >
      🤝 <b>Khách của CTV {m.ctvName || m.ctvCode}</b>
      {m.customerName ? ` · ${m.customerName}` : ''}
      <div className="text-xs font-semibold">Đã báo cho CTV biết khách tới quầy.</div>
    </div>
  )
}
