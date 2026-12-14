'use client'

import { useEffect, useRef, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { markNotificationsReadAction } from '../actions'
import type { CtvNotification } from '../domain/lead'

/** Chuông thông báo cho CTV: khách tới quầy, khách đã mua vé. Tự cập nhật 20 giây; có thông báo mới thì báo ngay. */
export function NotificationBell({ unread, rows }: { unread: number; rows: CtvNotification[] }) {
  useLiveRefresh(20000)
  const toast = useToast()
  const [open, setOpen] = useState(false)
  const [, start] = useTransition()
  const seen = useRef(unread)

  useEffect(() => {
    if (unread > seen.current) {
      const newest = rows.find((r) => !r.read)
      toast(`🔔 ${newest?.message ?? 'Có thông báo mới'}`, 'success')
      if (typeof navigator !== 'undefined' && 'vibrate' in navigator) navigator.vibrate?.(200)
    }
    seen.current = unread
  }, [unread, rows, toast])

  function openList() {
    setOpen(true)
    if (unread > 0) start(async () => void (await safeAction(markNotificationsReadAction())))
  }

  return (
    <>
      <button
        type="button"
        onClick={openList}
        aria-label={`Thông báo${unread ? `, ${unread} chưa đọc` : ''}`}
        className="relative px-3 min-h-11 sm:min-h-0 sm:py-1 rounded-lg text-xs font-semibold whitespace-nowrap border border-amber-300 bg-amber-50 text-amber-900 hover:bg-amber-100"
      >
        🔔 Thông báo
        {unread > 0 && (
          <span className="absolute -top-1.5 -right-1.5 min-w-5 h-5 px-1 grid place-items-center rounded-full bg-rose-600 text-white text-[11px] font-extrabold">
            {unread}
          </span>
        )}
      </button>
      <Modal open={open} onClose={() => setOpen(false)} title="🔔 Thông báo khách của tôi">
        {rows.length === 0 ? (
          <p className="text-sm text-slate-600">Chưa có thông báo nào.</p>
        ) : (
          <ul className="space-y-2">
            {rows.map((r) => (
              <li
                key={r.id}
                className={`rounded-xl border p-3 text-sm ${r.kind === 'da_mua' ? 'border-emerald-300 bg-emerald-50' : 'border-amber-300 bg-amber-50'}`}
              >
                <div className="font-bold text-slate-900">
                  {r.kind === 'da_mua' ? '✅ ' : '📍 '}
                  {r.message}
                </div>
                <div className="text-xs text-slate-600">{formatTimeDate(r.createdAt)}</div>
              </li>
            ))}
          </ul>
        )}
      </Modal>
    </>
  )
}
