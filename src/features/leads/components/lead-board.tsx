'use client'

import Link from 'next/link'
import { useCallback, useEffect, useRef, useState } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { useToast } from '@/shared/ui/toast'
import { leadBoardAction, leadToWaitlistAction } from '../actions'
import type { BoardLead } from '../domain/lead'

/**
 * Bảng khách CTV hôm nay cho quầy vé: CTV gửi SĐT → hiện ở đây (SĐT che).
 * Quầy tra theo 3 số cuối / số đủ / tên; khách chưa mua có nút đưa vào hàng chờ và nút bán vé thẳng. Tự tải lại mỗi 20 giây.
 */
export function LeadBoard({ canWaitlist, canSell }: { canWaitlist: boolean; canSell: boolean }) {
  const toast = useToast()
  const [q, setQ] = useState('')
  const [rows, setRows] = useState<BoardLead[] | null>(null)
  const [error, setError] = useState('')
  const [busy, setBusy] = useState<string | null>(null)
  const seq = useRef(0)
  const qRef = useRef(q)
  qRef.current = q

  const load = useCallback(async () => {
    const id = ++seq.current
    const res = await safeAction(leadBoardAction(qRef.current))
    if (id !== seq.current) return
    if (res.ok) {
      setRows(res.data)
      setError('')
    } else {
      setError(res.error)
    }
  }, [])

  useEffect(() => {
    const t = setTimeout(load, q ? 300 : 0)
    return () => clearTimeout(t)
  }, [q, load])

  useEffect(() => {
    const id = setInterval(() => {
      if (document.visibilityState === 'visible') void load()
    }, 20000)
    return () => clearInterval(id)
  }, [load])

  async function toWaitlist(l: BoardLead) {
    setBusy(l.id)
    const res = await safeAction(leadToWaitlistAction(l.id))
    setBusy(null)
    if (!res.ok) {
      toast(res.error, 'error')
      return
    }
    toast('Đã đưa vào hàng chờ đăng ký')
    void load()
  }

  const total = rows?.length ?? 0
  const moi = rows?.filter((r) => r.status === 'moi').length ?? 0

  return (
    <div className="bg-white rounded-2xl border border-slate-200 overflow-hidden max-w-4xl">
      <div className="px-4 py-3 border-b border-slate-200 bg-slate-50 space-y-2">
        <div className="text-sm font-bold text-slate-900">
          Khách CTV hôm nay ({total}) · chưa mua vé {moi}
        </div>
        <input
          inputMode="search"
          autoComplete="off"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          placeholder="Tra: 3 số cuối, số điện thoại đủ, tên khách hoặc tên CTV"
          className="w-full px-3 py-2 rounded-lg border border-slate-300 text-sm focus:border-imperial-600 focus:outline-none"
        />
      </div>
      {error && (
        <p role="alert" className="px-4 py-2 text-xs text-rose-700 font-semibold">
          {error}
        </p>
      )}
      <div className="divide-y divide-slate-100">
        {rows === null && !error && <div className="p-4 text-center text-xs text-slate-500">Đang tải…</div>}
        {rows?.length === 0 && (
          <div className="p-4 text-center text-xs text-slate-500">
            {q ? 'Không có khách CTV nào khớp.' : 'Hôm nay CTV chưa gửi khách nào.'}
          </div>
        )}
        {rows?.map((l) => (
          <div key={l.id} className="p-3 text-xs flex items-start gap-3">
            <div className="flex-1 min-w-0">
              <div className="text-lg font-extrabold text-slate-900 tracking-wide">
                📞 <span className="font-mono">{l.phone}</span>
              </div>
              <div className="font-bold text-sm text-slate-800">{l.customerName || 'Khách'}</div>
              <div className="text-slate-700 text-[13px] flex flex-wrap gap-x-3">
                <span>⏰ {formatTimeDate(l.createdAt).slice(0, 5)}</span>
                <span className="font-bold">👥 {l.guests} khách</span>
                <span className="font-semibold text-imperial-700">🎫 {l.routeName || 'Chưa chọn gói'}</span>
                <span className="font-semibold text-emerald-700">🤝 CTV {l.ctvName || l.ctvCode}</span>
              </div>
              {l.note && <div className="text-slate-500">📝 {l.note}</div>}
              {l.status === 'da_mua' && (
                <div className="text-emerald-700 font-semibold">Đã mua vé · mã đơn {l.orderCode}</div>
              )}
            </div>
            <div className="flex flex-col items-end gap-1.5">
              {l.status === 'da_mua' ? (
                <span className="px-2 py-0.5 rounded-full font-bold bg-emerald-100 text-emerald-800">
                  Đã mua vé
                </span>
              ) : l.inWaitlist ? (
                <span className="px-2 py-0.5 rounded-full font-bold bg-sky-100 text-sky-800">
                  Đang trong hàng chờ
                </span>
              ) : (
                <>
                  <span className="px-2 py-0.5 rounded-full font-bold bg-amber-100 text-amber-800">
                    Chưa tới quầy
                  </span>
                  {canWaitlist && (
                    <button
                      type="button"
                      disabled={busy === l.id}
                      onClick={() => toWaitlist(l)}
                      className="w-full px-3 py-2.5 rounded-lg bg-imperial-700 text-white font-bold disabled:opacity-60"
                    >
                      ⏳ Đưa vào hàng chờ
                    </button>
                  )}
                  {canSell && (
                    <Link
                      href={`/ban-nhanh?ctv=${l.id}`}
                      prefetch={false}
                      className="w-full px-3 py-2.5 rounded-lg gold-gradient text-slate-900 font-extrabold text-center"
                    >
                      🎫 Bán vé
                    </Link>
                  )}
                </>
              )}
            </div>
          </div>
        ))}
      </div>
    </div>
  )
}
