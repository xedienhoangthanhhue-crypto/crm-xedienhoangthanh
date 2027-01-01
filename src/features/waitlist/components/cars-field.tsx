'use client'

import { guestsForCars, MAX_WAIT_CARS } from '../domain/waitlist'

const btn =
  'size-14 shrink-0 rounded-xl bg-slate-100 hover:bg-slate-200 text-3xl font-bold disabled:opacity-40'

/** Ô chọn số xe, nút − / + giống màn Bán nhanh (chủ yêu cầu 01/01/2027). Mỗi xe 7 khách. */
export function CarsField({ value, onChange }: { value: string; onChange: (v: string) => void }) {
  const n = Number(value) || 0
  const set = (v: number) => onChange(String(Math.min(MAX_WAIT_CARS, Math.max(1, v))))
  return (
    <div>
      <label htmlFor="wl-cars" className="block text-xs font-bold text-slate-600">
        Số xe
      </label>
      <div className="mt-1 flex items-center gap-2">
        <button
          type="button"
          aria-label="Giảm số xe"
          disabled={n <= 1}
          onClick={() => set(n - 1)}
          className={btn}
        >
          −
        </button>
        <input
          id="wl-cars"
          inputMode="numeric"
          value={value}
          onChange={(e) => {
            const d = e.target.value.replace(/\D/g, '').slice(0, 2)
            onChange(d === '' ? '' : String(Math.min(MAX_WAIT_CARS, Number(d))))
          }}
          onBlur={() => set(n)}
          className="w-16 h-14 text-center text-3xl font-extrabold rounded-xl border-2 border-imperial-600"
        />
        <button
          type="button"
          aria-label="Tăng số xe"
          disabled={n >= MAX_WAIT_CARS}
          onClick={() => set(n + 1)}
          className={btn}
        >
          +
        </button>
        <div className="text-sm whitespace-nowrap">
          → <b className="text-imperial-700 text-lg">{n} xe</b>
          <div className="text-xs text-slate-500">{guestsForCars(n)} khách</div>
        </div>
      </div>
      <p className="text-[11px] text-slate-500 mt-1">Mỗi xe tính 7 khách.</p>
    </div>
  )
}
