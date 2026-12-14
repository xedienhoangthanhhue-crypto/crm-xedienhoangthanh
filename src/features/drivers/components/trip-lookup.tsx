'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { tripLookupAction } from '../actions'
import type { LookupRow } from '../domain/board'

/** Khách phàn nàn: gõ 3 số cuối SĐT hoặc mã vé → ra xe nào, lái xe nào, đón / trả lúc mấy giờ, trả ở đâu. */
export function TripLookup() {
  const [q, setQ] = useState('')
  const [rows, setRows] = useState<LookupRow[] | null>(null)
  const [err, setErr] = useState('')
  const [pending, start] = useTransition()

  function search() {
    setErr('')
    start(async () => {
      const res = await safeAction(tripLookupAction(q))
      if (!res.ok) {
        setRows(null)
        setErr(res.error)
        return
      }
      setRows(res.data)
    })
  }

  return (
    <section className="space-y-2 rounded-2xl bg-amber-50 border-2 border-amber-300 p-3">
      <h2 className="font-extrabold text-slate-900">🔎 Khách phàn nàn: ai chạy chuyến này?</h2>
      <p className="text-xs text-slate-600">Gõ 3 số cuối hoặc cả số SĐT của khách (ví dụ 111) hoặc mã vé.</p>
      <form
        className="flex gap-2"
        onSubmit={(e) => {
          e.preventDefault()
          search()
        }}
      >
        <input
          aria-label="3 số cuối SĐT hoặc mã vé"
          inputMode="text"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          placeholder="111, cả số SĐT, hoặc mã vé"
          className="flex-1 min-w-0 rounded-xl border-2 border-slate-300 bg-white px-3 py-2 text-lg font-bold"
        />
        <button
          type="submit"
          disabled={pending || q.trim().length < 3}
          className="px-4 rounded-xl bg-slate-900 text-white font-bold disabled:opacity-50"
        >
          {pending ? '…' : 'Tra'}
        </button>
      </form>
      {err && (
        <p role="alert" className="text-sm font-semibold text-rose-700">
          {err}
        </p>
      )}
      {rows && rows.length === 0 && (
        <p className="text-sm text-slate-700">Không thấy chuyến nào khớp (30 ngày gần nhất).</p>
      )}
      {rows && rows.length > 0 && (
        <ul className="space-y-2">
          {rows.map((r) => (
            <li key={r.code} className="rounded-xl bg-white border border-slate-300 p-3 text-sm space-y-1">
              <div className="flex flex-wrap items-center justify-between gap-1">
                <b className="text-slate-900">{r.code}</b>
                <span className="text-slate-500">
                  {formatTimeDate(r.createdAt)} · {r.status}
                </span>
              </div>
              <div className="text-slate-700">
                {r.phoneMasked ? `${r.phoneMasked} · ` : ''}
                {r.routeName.replace(/\s*\(.*\)\s*$/, '')} · {r.guests} khách
              </div>
              {r.drivers ? (
                <div className="rounded-lg bg-blue-50 border border-blue-300 p-2 text-slate-900">
                  🚗 Xe <b>{r.cars || '—'}</b> · 🧑‍✈️ Lái xe <b>{r.drivers}</b>
                  <div className="text-xs text-slate-700">
                    {r.startedAt ? `Đón ${formatTimeDate(r.startedAt)}` : 'Chưa đón'}
                    {r.dropoffAt ? ` · trả ${formatTimeDate(r.dropoffAt)}` : ''}
                    {r.dropoffPlace ? ` · 📍 ${r.dropoffPlace}` : ''}
                  </div>
                </div>
              ) : (
                <div className="text-slate-500">Chưa có lái xe nhận chuyến này.</div>
              )}
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
