'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { coverAction, reportFaultAction } from '../actions'

/** Báo hỏng xe đang giữ; ngay bên dưới là ô riêng ghi làm thay ca cho đồng nghiệp (SOP lái xe). */
export function FaultForm({ roster }: { roster: { code: string; name: string }[] }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [desc, setDesc] = useState('')
  const [cover, setCover] = useState('')

  return (
    <>
      <details className="rounded-xl border border-slate-200 bg-white">
        <summary className="cursor-pointer p-3 text-sm font-semibold text-slate-700">🛠️ Báo hỏng xe</summary>
        <div className="p-3 pt-0 space-y-3 text-sm">
          <div className="space-y-2">
            <label htmlFor="dv-fault" className="block text-xs font-bold text-slate-600">
              Xe bị lỗi gì?
            </label>
            <textarea
              id="dv-fault"
              rows={2}
              value={desc}
              onChange={(e) => setDesc(e.target.value)}
              placeholder="VD: lốp sau xẹp, đèn trái không sáng"
              className="w-full px-3 py-2 rounded-lg border border-slate-300"
            />
            <button
              type="button"
              disabled={pending}
              onClick={() =>
                start(async () => {
                  const res = await safeAction(reportFaultAction({ description: desc }))
                  toast(
                    res.ok ? 'Đã báo hỏng — xe chuyển Bảo trì, điều hành và kỹ thuật sẽ thấy' : res.error,
                    res.ok ? 'success' : 'warning',
                  )
                  if (res.ok) setDesc('')
                })
              }
              className="w-full py-3 rounded-xl bg-rose-600 text-white font-bold disabled:opacity-60"
            >
              BÁO HỎNG
            </button>
          </div>
        </div>
      </details>
      <details className="rounded-xl border border-slate-200 bg-white">
        <summary className="cursor-pointer p-3 text-sm font-semibold text-slate-700">🤝 Làm thay ca</summary>
        <div className="p-3 pt-0 space-y-3 text-sm">
          <div className="space-y-2">
            <label htmlFor="dv-cover" className="block text-xs font-bold text-slate-600">
              Làm thay ca cho
            </label>
            <select
              id="dv-cover"
              value={cover}
              onChange={(e) => setCover(e.target.value)}
              className="w-full px-3 py-2.5 rounded-lg border border-slate-300"
            >
              <option value="">— Chọn người —</option>
              {roster.map((r) => (
                <option key={r.code} value={r.code}>
                  {r.name}
                </option>
              ))}
            </select>
            <button
              type="button"
              disabled={pending || !cover}
              onClick={() =>
                start(async () => {
                  const res = await safeAction(coverAction({ staff: cover }))
                  toast(
                    res.ok ? 'Đã ghi — chờ tổ trưởng / vận hành xác nhận' : res.error,
                    res.ok ? 'success' : 'warning',
                  )
                })
              }
              className="w-full py-3 rounded-xl border-2 border-slate-300 font-bold disabled:opacity-50"
            >
              Ghi làm thay ca
            </button>
          </div>
        </div>
      </details>
    </>
  )
}
