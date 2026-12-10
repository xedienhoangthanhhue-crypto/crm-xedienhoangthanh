'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { roadOrderAction } from '../actions'
import type { RoadRoute } from '../domain/driver'

const field = 'w-full px-3 py-2.5 rounded-lg border border-slate-300 text-base'

/** Khách dọc đường: KHÔNG cần quầy duyệt. Bấm là có vé, xe chạy luôn; lái xe thu tiền mặt, về nộp quầy. */
export function RoadForm({ routes }: { routes: RoadRoute[] }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [guests, setGuests] = useState(2)
  const [route, setRoute] = useState('')
  const [note, setNote] = useState('')
  const [confirm, setConfirm] = useState(false)
  const picked = routes.find((r) => r.code === route)

  function send() {
    start(async () => {
      const res = await safeAction(roadOrderAction({ guests, route, note: note || undefined }))
      setConfirm(false)
      if (!res.ok) {
        toast(res.error, 'warning')
        return
      }
      toast(`Đã tạo vé ${res.data.code} — thu khách ${formatVnd(res.data.amount)} tiền mặt, về nộp quầy`)
      setNote('')
    })
  }

  return (
    <details className="rounded-xl border border-slate-300 bg-white">
      <summary className="cursor-pointer p-3 text-sm font-semibold text-slate-800">
        🙋 Có khách dọc đường muốn đi
      </summary>
      <div className="p-3 pt-0 space-y-2 text-sm">
        <label className="flex items-center gap-2">
          Số khách
          <input
            type="number"
            min={1}
            max={7}
            value={guests}
            onChange={(e) => setGuests(Number(e.target.value))}
            className="w-16 px-2 py-1.5 rounded-lg border border-slate-300 text-center font-bold"
          />
        </label>
        <select
          aria-label="Gói khách muốn đi"
          value={route}
          onChange={(e) => setRoute(e.target.value)}
          className={field}
        >
          <option value="">— Khách muốn đi gói nào —</option>
          {routes.map((r) => (
            <option key={r.code} value={r.code}>
              {r.name} · {formatVnd(r.price)}
            </option>
          ))}
        </select>
        <input
          aria-label="Đón ở đâu"
          value={note}
          onChange={(e) => setNote(e.target.value)}
          placeholder="Đón ở đâu? (VD: trước Điện Kiến Trung)"
          className={field}
        />
        <p className="text-[11px] text-slate-600">
          Không cần chờ quầy duyệt. Thu tiền mặt của khách, về nộp lại quầy.
        </p>
        <button
          type="button"
          disabled={!picked}
          onClick={() => setConfirm(true)}
          className="w-full py-3 rounded-xl bg-imperial-700 text-white font-bold disabled:opacity-50"
        >
          ✅ Tạo vé & chở khách
        </button>
      </div>
      <Modal
        open={confirm}
        onClose={() => setConfirm(false)}
        title="Chở khách dọc đường?"
        subtitle={picked ? `${guests} khách · ${picked.name}` : ''}
      >
        <div className="space-y-3 text-sm">
          <p>
            Thu tiền mặt của khách: <b>{picked ? formatVnd(picked.price) : ''}</b>, về nộp quầy.
          </p>
          <div className="flex gap-2">
            <button
              type="button"
              disabled={pending}
              onClick={send}
              className="flex-1 py-2.5 rounded-xl bg-emerald-600 text-white font-bold disabled:opacity-60"
            >
              Tạo vé và chạy
            </button>
            <button
              type="button"
              onClick={() => setConfirm(false)}
              className="flex-1 py-2.5 rounded-xl border border-slate-300 font-semibold"
            >
              Hủy
            </button>
          </div>
        </div>
      </Modal>
    </details>
  )
}
