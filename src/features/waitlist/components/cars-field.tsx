'use client'

import { MAX_WAIT_CARS } from '../domain/waitlist'

/** Ô chọn số xe khách cần (mỗi xe 7 khách), bấm nhanh 1–4 hoặc gõ số. */
export function CarsField({ value, onChange }: { value: string; onChange: (v: string) => void }) {
  return (
    <div>
      <label htmlFor="wl-cars" className="block text-xs font-bold text-slate-600">
        Số xe <span className="font-normal text-slate-500">(mỗi xe 7 khách)</span>
      </label>
      <div className="mt-1 flex gap-1.5">
        <input
          id="wl-cars"
          inputMode="numeric"
          value={value}
          onChange={(e) => {
            const d = e.target.value.replace(/\D/g, '').slice(0, 2)
            onChange(Number(d) > MAX_WAIT_CARS ? String(MAX_WAIT_CARS) : d)
          }}
          className="w-16 px-2 py-2 rounded-lg border-2 border-imperial-600 text-center text-xl font-extrabold"
        />
        {[1, 2, 3, 4].map((n) => (
          <button
            key={n}
            type="button"
            aria-label={`${n} xe`}
            aria-pressed={value === String(n)}
            onClick={() => onChange(String(n))}
            className={`flex-1 min-h-11 rounded-lg border font-bold ${value === String(n) ? 'border-imperial-700 bg-purple-50 text-imperial-800' : 'border-slate-300 text-slate-700'}`}
          >
            {n}
          </button>
        ))}
      </div>
    </div>
  )
}
