'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { takeCarAction } from '../actions'
import { type CarChoice, carGroups, SWAP_REASONS } from '../domain/driver'

const field = 'w-full px-3 py-3 rounded-xl border border-slate-300 text-base'

type Props = {
  cars: CarChoice[]
  currentCar: string | null
  rejoin: boolean
  /** Đang chở khách: đổi xe giữa chuyến */
  running?: boolean
}

/**
 * NHẬN XE / ĐỔI XE: hiện đủ xe, ghi rõ ai đang giữ (chủ chốt 02/01/2027). Đang giữ xe thì được đổi chéo với người
 * đang rảnh, kể cả giữa chuyến; xe đang chở khách của người khác thì không chọn được.
 */
export function CarForm({ cars, currentCar, rejoin, running = false }: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [car, setCar] = useState(currentCar ?? '')
  const [reason, setReason] = useState('')
  // Đã tan ca là đã trả xe: nhận lại xe khác không phải "đổi xe", không hỏi lý do
  const changing = Boolean(!rejoin && currentCar && car && car !== currentCar)

  const groups = carGroups(cars, Boolean(currentCar && !rejoin))
  const holder = changing ? (cars.find((c) => c.code === car)?.holder ?? '') : ''
  const giveBack = holder !== '' && reason !== 'Xe hỏng' && reason !== 'Hết pin'

  function submit(e: React.FormEvent) {
    e.preventDefault()
    start(async () => {
      const res = await safeAction(takeCarAction({ car, reason: changing ? reason : undefined }))
      if (!res.ok) {
        toast(res.error, 'warning')
        return
      }
      const { withName, withCar } = res.data
      toast(
        !changing
          ? `Đã nhận xe ${car}`
          : withName && withCar
            ? `Đã đổi sang xe ${car}, ${withName} nhận xe ${withCar}`
            : `Đã đổi sang xe ${car}`,
      )
      setReason('')
    })
  }

  return (
    <form onSubmit={submit} className="bg-white rounded-2xl border border-slate-200 p-4 space-y-3">
      <div className="text-sm font-extrabold text-slate-900">
        {rejoin
          ? '🚗 Nhận lại xe để vào ca'
          : running
            ? '🔁 Đổi xe giữa chuyến'
            : currentCar
              ? '🔁 Đổi xe'
              : '🚗 Chọn xe · nhận xe'}
      </div>
      <div>
        <label htmlFor="dv-car" className="block text-xs font-bold text-slate-600 mb-1">
          {changing || running ? 'Xe muốn đổi sang *' : 'Xe bạn lái hôm nay *'}
        </label>
        <select id="dv-car" value={car} onChange={(e) => setCar(e.target.value)} className={field}>
          <option value="">— Chọn xe —</option>
          {groups.map((g) => (
            <optgroup key={g.label} label={g.label}>
              {g.cars.map((c) => (
                <option key={c.code} value={c.code} disabled={!g.can && !c.mine}>
                  {`Xe ${c.code}${c.mine ? ' (xe đang giữ)' : c.holder ? ` · ${c.holder}` : ''}`}
                </option>
              ))}
            </optgroup>
          ))}
        </select>
      </div>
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
      {holder && (
        <p className="p-3 rounded-xl bg-amber-50 border border-amber-300 text-sm font-semibold text-amber-900">
          {holder} đang giữ xe {car}.{' '}
          {giveBack
            ? `Bấm đổi thì ${holder} nhận xe ${currentCar} của bạn. Nhớ báo nhau trước.`
            : `Xe ${currentCar} của bạn không chạy được nên ${holder} phải chọn xe khác. Nhớ báo trước.`}
        </p>
      )}
      {running && (
        <p className="text-sm text-slate-600">
          Giờ chạy vẫn tính từ lúc đầu. Khách đã sang xe mới rồi hãy bấm.
        </p>
      )}
      <button
        type="submit"
        disabled={pending || (running && !changing)}
        className="w-full py-5 rounded-2xl text-xl font-extrabold text-white bg-blue-600 shadow-md disabled:opacity-60"
      >
        {pending
          ? 'ĐANG LƯU…'
          : changing
            ? `🔁 ĐỔI SANG XE ${car}`
            : running
              ? 'Chọn xe muốn đổi sang'
              : '🚗 NHẬN XE'}
      </button>
    </form>
  )
}
