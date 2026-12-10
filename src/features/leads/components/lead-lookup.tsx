'use client'

import { useEffect, useRef, useState } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { lookupLeadAction } from '../actions'
import { cleanLast3, describeMatch, isLast3, type LeadMatch } from '../domain/lead'

/** Ô "Khách CTV: 3 số cuối SĐT" ở Bán nhanh. Gõ đủ 3 số → tra sau 250ms; SĐT hiển thị đã che. */
export function LeadLookup({ onPick }: { onPick: (lead: LeadMatch) => void }) {
  const [value, setValue] = useState('')
  const [matches, setMatches] = useState<LeadMatch[] | null>(null)
  const [error, setError] = useState('')
  const seq = useRef(0)

  useEffect(() => {
    if (!isLast3(value)) {
      setMatches(null)
      setError('')
      return
    }
    const id = ++seq.current
    const t = setTimeout(async () => {
      const res = await safeAction(lookupLeadAction(value))
      if (id !== seq.current) return
      if (res.ok) {
        setMatches(res.data)
        setError('')
      } else {
        setMatches(null)
        setError(res.error)
      }
    }, 250)
    return () => clearTimeout(t)
  }, [value])

  return (
    <div className="bg-white rounded-xl p-3 border border-slate-200 text-xs space-y-2">
      <div className="flex flex-wrap items-center gap-2">
        <label htmlFor="qs-lead-last3" className="font-semibold text-slate-600">
          🙋 Khách CTV:
        </label>
        <input
          id="qs-lead-last3"
          inputMode="numeric"
          autoComplete="off"
          maxLength={3}
          value={value}
          onChange={(e) => setValue(cleanLast3(e.target.value))}
          placeholder="3 số cuối SĐT"
          className="w-36 px-3 py-1.5 rounded-lg border border-slate-300 font-bold tracking-widest focus:border-imperial-600 focus:outline-none"
        />
        <span className="text-slate-400">khách CTV đã giữ chỗ hôm nay</span>
      </div>
      {error && (
        <p role="alert" className="text-rose-700 font-semibold">
          {error}
        </p>
      )}
      {matches?.length === 0 && (
        <p className="text-slate-500">Không có khách CTV nào khớp 3 số này hôm nay.</p>
      )}
      {matches?.map((m) => (
        <div
          key={m.id}
          className="flex items-center gap-2 p-2.5 rounded-xl border border-amber-300 bg-amber-50"
        >
          <div className="flex-1 min-w-0">
            <div className="font-bold text-slate-900">
              {describeMatch(m, formatTimeDate(m.createdAt).slice(0, 5))}
            </div>
            <div className="font-mono text-slate-500">{m.phoneMasked}</div>
          </div>
          <button
            type="button"
            onClick={() => {
              onPick(m)
              setValue('')
              setMatches(null)
            }}
            className="px-4 py-2 rounded-lg bg-imperial-700 text-white font-bold"
          >
            Dùng
          </button>
        </div>
      ))}
    </div>
  )
}
