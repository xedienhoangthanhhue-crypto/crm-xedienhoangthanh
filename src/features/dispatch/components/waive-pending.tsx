'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { decideWaiveAction } from '../actions'
import type { WaivePending } from '../domain/dispatch'

/**
 * Quầy xin hủy / giảm bù giờ. Người có quyền miễn (anh Thạnh, điều hành, giám đốc) đồng ý hoặc không;
 * người xin không tự duyệt — máy chủ chặn, nút chỉ là gợi ý. Có yêu cầu mới thì RequestBell báo và tải lại trang.
 */
export function WaivePendingPanel({ rows }: { rows: WaivePending[] }) {
  const toast = useToast()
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
      toast(
        approve
          ? `Đã đồng ý hủy bù giờ xe ${r.cars || r.code}`
          : `Đã trả lời không đồng ý, xe ${r.cars || r.code} vẫn thu đủ`,
      )
    })
  }

  if (rows.length === 0) return null
  return (
    <div
      id="cho-duyet"
      className="bg-amber-50 rounded-xl p-4 border-2 border-amber-400 shadow-xs scroll-mt-4"
    >
      <h3 className="text-sm font-bold text-amber-900">⚖️ Chờ duyệt hủy bù giờ ({rows.length})</h3>
      <p className="text-xs text-amber-800 mb-3">
        Quầy đang chờ trả lời: chưa thu tiền khách và chưa chốt ca được.
      </p>
      <div className="space-y-2">
        {rows.map((r) => {
          const own = r.mine
          return (
            <div key={r.code} className="p-3 rounded-lg bg-white border border-amber-300 text-xs">
              <div className="text-base font-extrabold text-slate-900">
                Xe {r.cars || '—'} · trễ {r.overtimeMin} phút · {formatVnd(r.waiveAmount)}
              </div>
              {r.waiveAmount < r.owed && (
                <div className="font-bold text-amber-800">
                  Chỉ xin giảm {formatVnd(r.waiveAmount)} trong {formatVnd(r.owed)}
                </div>
              )}
              <div className="mt-2 p-2.5 rounded-lg bg-amber-50 border border-amber-200 text-sm text-slate-900">
                Lý do: <b>{r.reason || 'không ghi'}</b>
              </div>
              <div className="mt-2 text-slate-600">
                Người xin: <b>{r.by || '—'}</b>
                {r.drivers ? ` · Lái xe: ${r.drivers}` : ''}
              </div>
              <div className="text-slate-600">
                {r.code} · {r.routeName.replace(/\s*\(.*\)\s*$/, '')}
                {r.dropoffAt ? ` · trả khách ${formatTimeDate(r.dropoffAt)}` : ' · chưa có ảnh trả khách'}
              </div>
              <div className="mt-3 flex flex-wrap gap-2">
                <button
                  type="button"
                  disabled={pending || own}
                  title={own ? 'Người xin không tự duyệt' : undefined}
                  onClick={() => decide(r, true)}
                  className="flex-1 min-h-11 px-3 rounded-lg bg-emerald-600 text-white text-sm font-bold whitespace-nowrap disabled:opacity-40"
                >
                  ✓ Đồng ý hủy
                </button>
                <button
                  type="button"
                  disabled={pending || own}
                  onClick={() => setReject(r)}
                  className="flex-1 min-h-11 px-3 rounded-lg border-2 border-rose-300 bg-white text-rose-700 text-sm font-bold whitespace-nowrap disabled:opacity-40"
                >
                  ✕ Không đồng ý
                </button>
                {own && (
                  <span className="self-center text-slate-500">
                    Yêu cầu do chính bạn gửi, nhờ người khác trả lời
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
        title={`Không đồng ý hủy · xe ${reject?.cars || (reject?.code ?? '')}`}
      >
        <div className="space-y-3 text-sm">
          <label htmlFor="reject-note" className="block text-xs font-bold text-slate-700">
            Vì sao không đồng ý (quầy sẽ đọc được)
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
              Gửi trả lời, thu đủ
            </button>
          </div>
        </div>
      </Modal>
    </div>
  )
}
