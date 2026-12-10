'use client'

import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import { createLeadAction } from '../actions'
import { DEFAULT_LEAD_GUESTS, type LeadRoute } from '../domain/lead'

const field = 'w-full px-3 py-3 rounded-xl border border-slate-300 text-base'

/** Form CTV ghi khách đã tư vấn ngoài cổng. Nút to, dùng trên điện thoại (phong cách màn Lái xe). */
export function LeadForm({ routes }: { routes: LeadRoute[] }) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [phone, setPhone] = useState('')
  const [name, setName] = useState('')
  const [guests, setGuests] = useState(DEFAULT_LEAD_GUESTS)
  const [routeCode, setRouteCode] = useState(
    routes.find((r) => r.code === 'T02')?.code ?? routes[0]?.code ?? '',
  )
  const [note, setNote] = useState('')
  const [error, setError] = useState('')

  function save(e: React.FormEvent) {
    e.preventDefault()
    setError('')
    start(async () => {
      const res = await safeAction(
        createLeadAction({
          phone,
          name: name || undefined,
          guests,
          routeCode,
          note: note || undefined,
        }),
      )
      if (!res.ok) {
        setError(res.error)
        toast(res.error, 'warning')
        return
      }
      toast('Đã ghi khách — quầy gõ 3 số cuối SĐT là bán được')
      setPhone('')
      setName('')
      setNote('')
      setGuests(DEFAULT_LEAD_GUESTS)
      router.refresh()
    })
  }

  return (
    <form onSubmit={save} className="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
      <div className="text-sm font-extrabold text-slate-900">🙋 Ghi khách vừa tư vấn</div>
      <div>
        <label htmlFor="lead-phone" className="block text-xs font-bold text-slate-600 mb-1">
          SĐT khách *
        </label>
        <input
          id="lead-phone"
          type="tel"
          inputMode="numeric"
          autoComplete="off"
          required
          value={phone}
          onChange={(e) => setPhone(e.target.value)}
          placeholder="0905..."
          className={`${field} text-xl font-bold tracking-wide`}
        />
      </div>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
        <div>
          <label htmlFor="lead-name" className="block text-xs font-bold text-slate-600 mb-1">
            Tên khách
          </label>
          <input id="lead-name" value={name} onChange={(e) => setName(e.target.value)} className={field} />
        </div>
        <div>
          <div className="block text-xs font-bold text-slate-600 mb-1">Số khách</div>
          <div className="flex items-center gap-2">
            <button
              type="button"
              aria-label="Giảm số khách"
              onClick={() => setGuests((g) => Math.max(1, g - 1))}
              className="w-12 h-12 rounded-xl bg-slate-100 text-2xl font-bold"
            >
              −
            </button>
            <div className="w-14 text-center text-2xl font-extrabold" aria-live="polite">
              {guests}
            </div>
            <button
              type="button"
              aria-label="Tăng số khách"
              onClick={() => setGuests((g) => Math.min(99, g + 1))}
              className="w-12 h-12 rounded-xl bg-slate-100 text-2xl font-bold"
            >
              +
            </button>
          </div>
        </div>
      </div>
      <div>
        <div className="text-xs font-bold text-slate-600 mb-1">Gói muốn đi</div>
        <div className="grid grid-cols-2 gap-2">
          {routes.map((r) => {
            const on = r.code === routeCode
            return (
              <button
                key={r.code}
                type="button"
                aria-pressed={on}
                onClick={() => setRouteCode(r.code)}
                className={`p-2.5 rounded-xl border-2 text-left ${on ? 'border-imperial-700 bg-purple-50 ring-2 ring-imperial-600' : 'border-slate-200'}`}
              >
                <div className="text-xs font-bold text-slate-900 leading-tight">{r.name}</div>
                <div className="text-sm font-extrabold text-imperial-700 mt-1">{formatVnd(r.price)}/xe</div>
              </button>
            )
          })}
        </div>
      </div>
      <div>
        <label htmlFor="lead-note" className="block text-xs font-bold text-slate-600 mb-1">
          Ghi chú
        </label>
        <input id="lead-note" value={note} onChange={(e) => setNote(e.target.value)} className={field} />
      </div>
      <p role="alert" className="text-sm font-semibold text-rose-700 min-h-[1.25rem]">
        {error}
      </p>
      <button
        type="submit"
        disabled={pending}
        className="w-full py-4 rounded-2xl text-xl font-extrabold text-slate-900 gold-gradient shadow-md disabled:opacity-60"
      >
        {pending ? 'ĐANG LƯU…' : 'LƯU'}
      </button>
    </form>
  )
}
