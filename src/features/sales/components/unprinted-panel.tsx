'use client'

import { useRouter } from 'next/navigation'
import { useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { markPrintedAction } from '../actions'
import type { UnprintedTicket } from '../domain/types'

/** In lại vé: mở cửa sổ in NGAY lúc bấm (trình duyệt chỉ cho mở khi vừa bấm). */
export function reprintUrl(code: string, noQr = false) {
  return `/in/ve/${encodeURIComponent(code)}?print=1${noQr ? '&noqr=1' : ''}`
}

/** Danh sách vé đã lưu nhưng chưa xác nhận "đã in" (0118). Không có vé nào chưa in thì không hiện gì. */
export function UnprintedPanel({ tickets }: { tickets: UnprintedTicket[] }) {
  const toast = useToast()
  const router = useRouter()
  const [pending, start] = useTransition()
  if (tickets.length === 0) return null

  const confirm = (codes: string[]) =>
    start(async () => {
      const res = await safeAction(markPrintedAction(codes))
      toast(res.ok ? 'Đã ghi nhận đã in vé' : res.error, res.ok ? 'success' : 'error')
      if (res.ok) router.refresh()
    })

  return (
    <div className="rounded-xl border-2 border-rose-400 bg-rose-50 overflow-hidden">
      <div className="px-4 py-2.5 bg-rose-100 border-b border-rose-300 text-sm font-extrabold text-rose-900 flex items-center gap-2">
        <span className="flex-1">🖨️ CÓ {tickets.length} VÉ CHƯA IN</span>
        {tickets.length > 1 && (
          <button
            type="button"
            disabled={pending}
            onClick={() => confirm(tickets.map((t) => t.code))}
            className="px-2 py-1 rounded-lg bg-white border border-rose-300 text-xs font-bold disabled:opacity-60"
          >
            Đã in hết
          </button>
        )}
      </div>
      <div className="p-3 space-y-2">
        {tickets.map((t) => (
          <div
            key={t.code}
            className="flex items-center gap-2 p-2.5 rounded-xl border border-rose-200 bg-white"
          >
            <div className="flex-1 min-w-0 text-xs">
              <div className="font-extrabold text-sm text-slate-800">{t.code}</div>
              <div className="truncate text-slate-600">
                {t.routeName} · {t.guests} khách
              </div>
            </div>
            <button
              type="button"
              onClick={() => window.open(reprintUrl(t.code), '_blank', 'width=420,height=700')}
              className="px-3 py-2 rounded-lg border border-slate-300 bg-white text-xs font-bold"
            >
              In lại
            </button>
            <button
              type="button"
              title="In vé không có mã QR, dùng khi bán lại vé cho khách mới"
              onClick={() => window.open(reprintUrl(t.code, true), '_blank', 'width=420,height=700')}
              className="px-3 py-2 rounded-lg border border-amber-400 bg-amber-50 text-xs font-bold"
            >
              In không QR
            </button>
            <button
              type="button"
              disabled={pending}
              onClick={() => confirm([t.code])}
              className="px-3 py-2 rounded-lg bg-emerald-600 text-white text-xs font-bold disabled:opacity-60"
            >
              Đã in rồi
            </button>
          </div>
        ))}
      </div>
    </div>
  )
}
