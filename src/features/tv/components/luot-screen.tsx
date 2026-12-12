'use client'

import { useEffect, useState } from 'react'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import type { TvData } from '../server'
import { CarsPanel } from './cars-panel'

const KEY = 'ht_luot_last3'
const mins = (from: string, now: number) => Math.max(0, Math.floor((now - new Date(from).getTime()) / 60000))

/** Khách quét QR trên tivi: gõ 3 số cuối SĐT để biết mình đứng thứ mấy. Dữ liệu chỉ có 3 số cuối, lọc ngay trên máy khách. */
export function LuotScreen({ data }: { data: TvData | null }) {
  useLiveRefresh(15000)
  const [last3, setLast3] = useState('')
  useEffect(() => {
    setLast3(localStorage.getItem(KEY) ?? '')
  }, [])
  const set = (v: string) => {
    const d = v.replace(/\D/g, '').slice(0, 3)
    setLast3(d)
    localStorage.setItem(KEY, d)
  }
  const now = data ? new Date(data.now).getTime() : Date.now()
  const idx = data && last3.length === 3 ? data.tickets.findIndex((t) => t.last3 === last3) : -1
  const mine = idx >= 0 && data ? data.tickets[idx] : null
  const wl = data && last3.length === 3 ? data.waitlist.find((w) => w.last3 === last3) : undefined

  return (
    <div className="min-h-screen bg-linear-to-b from-blue-950 to-slate-900 text-white p-5 flex flex-col items-center">
      <div className="w-full max-w-md space-y-5 pt-6">
        <div className="text-center">
          <div className="text-amber-300 font-bold tracking-widest text-xs">XE ĐIỆN HOÀNG THÀNH · HUẾ</div>
          <h1 className="text-3xl font-extrabold mt-1">Xem lượt chờ xe</h1>
        </div>
        <label className="block rounded-2xl bg-white/10 border border-white/15 p-4">
          <span className="text-sm text-slate-200">Nhập 3 số cuối điện thoại đã đăng ký</span>
          <input
            inputMode="numeric"
            value={last3}
            onChange={(e) => set(e.target.value)}
            placeholder="•••"
            className="mt-2 w-full rounded-xl bg-white text-slate-900 text-center text-4xl font-extrabold tracking-[0.5em] py-3"
          />
        </label>

        {last3.length === 3 && !mine && !wl && (
          <div className="rounded-2xl bg-white/10 p-5 text-center text-lg">
            Chưa thấy lượt nào với 3 số này. Nếu quý khách vừa mua vé, đợi vài giây rồi thử lại, hoặc hỏi quầy
            vé.
          </div>
        )}
        {mine && data && (
          <div className="rounded-3xl bg-linear-to-br from-amber-300 to-amber-500 text-slate-900 p-6 text-center shadow-xl">
            <div className="text-sm font-bold">LƯỢT CỦA QUÝ KHÁCH</div>
            <div className="text-8xl font-extrabold leading-none my-2">{idx + 1}</div>
            <div className="text-lg font-semibold">
              {idx < data.ready
                ? 'Sắp có xe đón, quý khách ra điểm đón nhé!'
                : `Phía trước còn ${idx} khách · đã chờ ${mins(mine.created_at, now)} phút`}
            </div>
          </div>
        )}
        {wl && (
          <div className="rounded-3xl bg-sky-500/20 border border-sky-300/50 p-6 text-center">
            <div className="text-sm font-bold text-sky-200">ĐĂNG KÝ CHỜ</div>
            <div className="text-6xl font-extrabold my-2">#{wl.seq}</div>
            <div className="text-lg">
              {wl.called
                ? 'Mời quý khách ra quầy mua vé ngay!'
                : `Đã chờ ${mins(wl.created_at, now)} phút, có xe về sẽ gọi theo thứ tự`}
            </div>
          </div>
        )}
        {data && (
          <div className="rounded-2xl bg-white/10 border border-white/15 p-4">
            <h2 className="font-extrabold text-lg text-amber-300 mb-2">
              Khách đang chờ ({data.tickets.length})
            </h2>
            {data.tickets.length === 0 ? (
              <p className="text-sm text-slate-300">Không có khách chờ, mua vé là có xe đón ngay.</p>
            ) : (
              <ol className="space-y-1.5">
                {data.tickets.slice(0, 30).map((t, i) => {
                  const m = mins(t.created_at, now)
                  const me = i === idx
                  return (
                    <li
                      key={t.created_at + t.last3}
                      className={`flex items-center gap-3 rounded-xl px-3 py-2 ${me ? 'bg-amber-400 text-slate-900 font-bold' : 'bg-white/10'}`}
                    >
                      <span className="w-7 text-center font-extrabold">{i + 1}</span>
                      <span className="flex-1 tracking-widest text-lg">
                        {`•••${t.last3}`}
                        {me ? '  (bạn)' : ''}
                      </span>
                      <span className="text-sm">{i < data.ready ? 'sắp được đón' : `chờ ${m} phút`}</span>
                    </li>
                  )
                })}
              </ol>
            )}
          </div>
        )}
        {data && <CarsPanel data={data} now={now} />}
        <p className="text-center text-xs text-slate-300 pb-6">Trang tự cập nhật mỗi 15 giây.</p>
      </div>
    </div>
  )
}
