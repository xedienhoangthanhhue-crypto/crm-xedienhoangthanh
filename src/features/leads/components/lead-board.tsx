'use client'

import { useCallback, useEffect, useRef, useState } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { useToast } from '@/shared/ui/toast'
import { leadBoardAction, leadToWaitlistAction } from '../actions'
import type { BoardLead } from '../domain/lead'

/**
 * Bảng khách CTV hôm nay cho quầy vé: CTV gửi SĐT → hiện ở đây (SĐT che).
 * Quầy tra theo 3 số cuối / số đủ / tên; khách chưa mua có nút đưa vào hàng chờ. Tự tải lại mỗi 20 giây.
 */
export function LeadBoard({ canWaitlist }: { canWaitlist: boolean }) {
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
              <div className="font-bold text-sm text-slate-900">
                {l.customerName || 'Khách'} · <span className="font-mono">{l.phoneMasked}</span>
              </div>
              <div className="text-slate-600">
                {formatTimeDate(l.createdAt).slice(0, 5)} · {l.guests} khách ·{' '}
                {l.routeName || 'Chưa chọn gói'} · CTV {l.ctvName || l.ctvCode}
                {l.note ? ` · ${l.note}` : ''}
              </div>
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
                      className="px-3 py-1.5 rounded-lg bg-imperial-700 text-white font-bold disabled:opacity-60"
                    >
                      ⏳ Đưa vào hàng chờ
                    </button>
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
