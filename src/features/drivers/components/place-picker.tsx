'use client'

import { useState } from 'react'

type Props = { places: string[]; value: string; onChange: (v: string) => void }

const OTHER = '__khac'

/** Chọn điểm trả khách: các điểm cố định + "Khác" để gõ khi khách xin trả điểm riêng. */
export function PlacePicker({ places, value, onChange }: Props) {
  const [other, setOther] = useState(false)
  const chip = (on: boolean) =>
    `px-3 py-2 rounded-xl text-sm font-bold border-2 ${on ? 'bg-blue-600 text-white border-blue-600' : 'bg-white text-slate-800 border-slate-300'}`
  return (
    <div className="space-y-2">
      <div className="text-sm font-bold text-slate-800">📍 Trả khách ở đâu?</div>
      <div className="flex flex-wrap gap-2">
        {places.map((p) => (
          <button
            key={p}
            type="button"
            onClick={() => {
              setOther(false)
              onChange(p)
            }}
            className={chip(!other && value === p)}
          >
            {p}
          </button>
        ))}
        <button
          type="button"
          onClick={() => {
            setOther(true)
            onChange('')
          }}
          className={chip(other)}
          data-kind={OTHER}
        >
          Khác…
        </button>
      </div>
      {other && (
        <input
          aria-label="Điểm trả khác"
          value={value}
          maxLength={60}
          onChange={(e) => onChange(e.target.value)}
          placeholder="Gõ nơi khách xin xuống"
          className="w-full px-3 py-2 rounded-xl border-2 border-slate-300 text-sm"
        />
      )}
    </div>
  )
}
