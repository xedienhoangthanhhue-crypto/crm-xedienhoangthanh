'use client'

import { useRouter } from 'next/navigation'
import { useEffect, useRef, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { decideWaiveAction } from '../actions'
import type { WaivePending } from '../domain/dispatch'

/**
 * Đề nghị miễn bù giờ vượt mức quầy tự miễn. Người thứ hai (điều hành / giám đốc) duyệt hoặc từ chối;
 * người đề nghị không tự duyệt — máy chủ chặn, nút chỉ là gợi ý.
 */
export function WaivePendingPanel({ rows, watch = false }: { rows: WaivePending[]; watch?: boolean }) {
  const toast = useToast()
  const router = useRouter()
  const seen = useRef(rows.length)
  // Người duyệt: tự tải lại mỗi 20 giây khi đang xem trang, có đề nghị mới thì báo ngay (không phải bấm tải lại).
  useEffect(() => {
    if (!watch) return
    const id = setInterval(() => {
      if (document.visibilityState === 'visible') router.refresh()
    }, 20_000)
    return () => clearInterval(id)
  }, [watch, router])
  useEffect(() => {
    if (watch && rows.length > seen.current) toast('Có đề nghị miễn bù giờ mới chờ duyệt', 'warning')
    seen.current = rows.length
  }, [rows.length, watch, toast])
  const [pending, start] = useTransition()
  const [reject, setReject] = useState<WaivePending | null>(null)
  const [note, setNote] = useState('')

  function decide(r: WaivePending, approve: boolean, why?: string) {
    start(async () => {
      const res = await safeAction(
        decideWaiveAction({ code: r.code, approve, ...(why ? { note: why } : {}) }),
      )
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setReject(null)
      setNote('')
      toast(approve ? `Đã duyệt miễn cho ${r.code}` : `Đã từ chối, ${r.code} vẫn thu đủ`)
    })
  }

  if (rows.length === 0) return null
  return (
    <div
      id="cho-duyet"
      className="bg-amber-50 rounded-xl p-4 border-2 border-amber-400 shadow-xs scroll-mt-4"
    >
      <h3 className="text-sm font-bold text-amber-900">⚖️ Chờ duyệt miễn bù giờ ({rows.length})</h3>
      <p className="text-xs text-amber-800 mb-3">
        Quầy xin miễn quá mức tự miễn. Trong lúc chờ, khách vẫn bị thu đủ. Chưa duyệt xong thì không chốt ca.
      </p>
      <div className="space-y-2">
        {rows.map((r) => {
          const own = r.mine
          return (
            <div key={r.code} className="p-3 rounded-lg bg-white border border-amber-300 text-xs">
              <div className="flex flex-wrap items-center gap-2">
                <span className="font-bold text-imperial-800">{r.code}</span>
                <span className="text-slate-600">
                  {r.routeName.replace(/\s*\(.*\)\s*$/, '')} · {r.guests} khách · xe {r.cars || '—'}
                  {r.drivers ? ` · 🧑‍✈️ ${r.drivers}` : ''}
                </span>
              </div>
              <div className="mt-1 text-slate-700">
                Quá <b>{r.overtimeMin} phút</b> · đang thu <b>{formatVnd(r.owed)}</b> · xin miễn{' '}
                <b className="text-rose-700">{formatVnd(r.waiveAmount)}</b>
                {r.dropoffAt
                  ? ` · trả khách ${formatTimeDate(r.dropoffAt)} (ảnh lái xe)`
                  : ' · chưa có ảnh trả khách'}
              </div>
              <div className="mt-1 text-slate-700">
                Người xin: <b>{r.by || '—'}</b> · Lý do: <i>{r.reason || 'không ghi'}</i>
              </div>
              <div className="mt-2 flex gap-2">
                <button
                  type="button"
                  disabled={pending || own}
                  title={own ? 'Người đề nghị không tự duyệt' : undefined}
                  onClick={() => decide(r, true)}
                  className="px-3 py-1.5 rounded-lg bg-emerald-600 text-white font-bold disabled:opacity-40"
                >
                  ✓ Duyệt miễn
                </button>
                <button
                  type="button"
                  disabled={pending || own}
                  onClick={() => setReject(r)}
                  className="px-3 py-1.5 rounded-lg border border-rose-300 bg-white text-rose-700 font-bold disabled:opacity-40"
                >
                  ✕ Từ chối
                </button>
                {own && (
                  <span className="self-center text-slate-500">
                    Bạn là người đề nghị — nhờ người khác duyệt
                  </span>
                )}
              </div>
            </div>
          )
        })}
      </div>
      <Modal
        open={Boolean(reject)}
        onClose={() => setReject(null)}
        title={`Từ chối miễn · ${reject?.code ?? ''}`}
      >
        <div className="space-y-3 text-sm">
          <label htmlFor="reject-note" className="block text-xs font-bold text-slate-700">
            Lý do từ chối
          </label>
          <input
            id="reject-note"
            value={note}
            maxLength={300}
            onChange={(e) => setNote(e.target.value)}
            className="w-full px-3 py-2 rounded-xl border border-slate-300"
          />
          <div className="flex gap-2">
            <button
              type="button"
              onClick={() => setReject(null)}
              className="flex-1 py-2.5 rounded-xl border border-slate-300 bg-white font-bold text-slate-700"
            >
              Hủy
            </button>
            <button
              type="button"
              disabled={pending || note.trim().length < 3}
              onClick={() => reject && decide(reject, false, note.trim())}
              className="flex-[2] py-2.5 rounded-xl bg-rose-600 text-white font-extrabold disabled:opacity-50"
            >
              Từ chối, thu đủ
            </button>
          </div>
        </div>
      </Modal>
    </div>
  )
}
