'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { takeCarAction } from '../actions'
import { CHECKLIST, type Checks, EMPTY_CHECKS, SWAP_REASONS } from '../domain/driver'

const field = 'w-full px-3 py-3 rounded-xl border border-slate-300 text-base'

type Props = { cars: string[]; currentCar: string | null; rejoin: boolean }

/** VÀO CA → NHẬN XE: chọn xe chưa ai giữ, nhập % pin, tick đủ kiểm xe (SOP lái xe). */
export function CarForm({ cars, currentCar, rejoin }: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [car, setCar] = useState(currentCar ?? '')
  const [battery, setBattery] = useState('')
  const [checks, setChecks] = useState<Checks>(EMPTY_CHECKS)
  const [reason, setReason] = useState('')
  // Đã tan ca là đã trả xe: nhận lại xe khác không phải "đổi xe", không hỏi lý do
  const changing = Boolean(!rejoin && currentCar && car && car !== currentCar)

  function submit(e: React.FormEvent) {
    e.preventDefault()
    start(async () => {
      const res = await safeAction(
        takeCarAction({
          car,
          battery: battery === '' ? undefined : Number(battery),
          checks,
          reason: changing ? reason : undefined,
        }),
      )
      if (!res.ok) {
        toast(res.error, 'warning')
        return
      }
      toast(changing ? `Đã đổi sang xe ${car}` : `Đã nhận xe ${car}`)
      if (Number(battery) < 30)
        toast(`Pin xe ${car} chỉ còn ${battery}% — báo Vận hành nếu không đủ chạy`, 'warning')
      setChecks(EMPTY_CHECKS)
      setBattery('')
      setReason('')
    })
  }

  return (
    <form onSubmit={submit} className="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
      <div className="text-sm font-extrabold text-slate-900">
        {rejoin ? '🚗 Nhận lại xe để vào ca' : currentCar ? '🔁 Đổi xe' : '🚗 Vào ca · nhận xe'}
      </div>
      <div>
        <label htmlFor="dv-car" className="block text-xs font-bold text-slate-600 mb-1">
          Xe bạn lái hôm nay *
        </label>
        <select id="dv-car" value={car} onChange={(e) => setCar(e.target.value)} className={field}>
          <option value="">— Chọn xe —</option>
          {cars.map((c) => (
            <option key={c} value={c}>
              Xe {c}
              {c === currentCar ? ' (xe đang giữ)' : ''}
            </option>
          ))}
        </select>
      </div>
      <div>
        <label htmlFor="dv-batt" className="block text-xs font-bold text-slate-600 mb-1">
          % pin còn lại *
        </label>
        <input
          id="dv-batt"
          type="number"
          inputMode="numeric"
          min={0}
          max={100}
          value={battery}
          onChange={(e) => setBattery(e.target.value)}
          className={`${field} text-xl font-bold`}
        />
      </div>
      <fieldset className="space-y-1.5">
        <legend className="text-xs font-bold text-slate-600 mb-1">
          Kiểm xe đầu ca (tick đủ mới nhận được)
        </legend>
        {CHECKLIST.map((c) => (
          <label
            key={c.key}
            className="flex items-center gap-3 p-2.5 rounded-xl border border-slate-200 text-base"
          >
            <input
              type="checkbox"
              checked={checks[c.key]}
              onChange={(e) => setChecks((cur) => ({ ...cur, [c.key]: e.target.checked }))}
              className="w-6 h-6 accent-emerald-600"
            />
            {c.label}
          </label>
        ))}
      </fieldset>
      {changing && (
        <div>
          <label htmlFor="dv-why" className="block text-xs font-bold text-slate-600 mb-1">
            Lý do đổi xe *
          </label>
          <select id="dv-why" value={reason} onChange={(e) => setReason(e.target.value)} className={field}>
            <option value="">— Chọn lý do —</option>
            {SWAP_REASONS.map((r) => (
              <option key={r} value={r}>
                {r}
              </option>
            ))}
          </select>
        </div>
      )}
      <button
        type="submit"
        disabled={pending}
        className="w-full py-5 rounded-2xl text-xl font-extrabold text-white bg-blue-600 shadow-md disabled:opacity-60"
      >
        {pending ? 'ĐANG LƯU…' : '🚗 NHẬN XE'}
      </button>
    </form>
  )
}
