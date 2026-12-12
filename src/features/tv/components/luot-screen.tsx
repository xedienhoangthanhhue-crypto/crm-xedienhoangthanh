'use client'

import { useEffect, useState } from 'react'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { freeCarsFor, nextUp } from '../domain/turn'
import type { TvData } from '../server'
import { CarsPanel } from './cars-panel'

const KEY = 'ht_luot_last3'
const mins = (from: string, now: number) => Math.max(0, Math.floor((now - new Date(from).getTime()) / 60000))

/** Khách quét QR trên tivi: gõ 3 số cuối SĐT đã đăng ký để biết mình đứng thứ mấy. Dữ liệu chỉ có 3 số cuối, lọc ngay trên máy khách. */
export function LuotScreen({ data }: { data: TvData | null }) {
  useLiveRefresh(15000)
  const [last3, setLast3] = useState('')
  const [pick, setPick] = useState<number | null>(null)
  useEffect(() => {
    setLast3(localStorage.getItem(KEY) ?? '')
    const k = Number(localStorage.getItem(`${KEY}_seq`))
    setPick(Number.isFinite(k) && k > 0 ? k : null)
  }, [])
  const set = (v: string) => {
    const d = v.replace(/\D/g, '').slice(0, 3)
    setLast3(d)
    setPick(null)
    localStorage.setItem(KEY, d)
    localStorage.removeItem(`${KEY}_seq`)
  }
  const choose = (seq: number) => {
    setPick(seq)
    localStorage.setItem(`${KEY}_seq`, String(seq))
  }
  const now = data ? new Date(data.now).getTime() : Date.now()
  const rows = data?.waitlist ?? []
  const matches = last3.length === 3 ? rows.filter((w) => w.last3 === last3) : []
  // Trùng 3 số cuối: khách tự chọn đúng lượt của mình (theo số thứ tự + số phút chờ)
  const chosen = matches.length === 1 ? matches[0] : (matches.find((w) => w.seq === pick) ?? null)
  const idx = chosen ? rows.findIndex((w) => w.seq === chosen.seq) : -1
  const mine = chosen
  const up = data ? nextUp(rows, freeCarsFor(data.ready, data.tickets.length)) : new Set<number>()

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

        {matches.length > 1 && !chosen && (
          <div className="rounded-2xl bg-white/10 border border-amber-300/50 p-4 space-y-2">
            <div className="text-sm">
              Có <b>{matches.length} khách</b> trùng 3 số cuối này. Quý khách bấm vào lượt của mình (nhìn số
              phút đã chờ):
            </div>
            {matches.map((w) => (
              <button
                key={w.seq}
                type="button"
                onClick={() => choose(w.seq)}
                className="w-full flex items-center justify-between rounded-xl bg-white text-slate-900 px-4 py-3 font-bold"
              >
                <span>
                  Lượt {rows.findIndex((r) => r.seq === w.seq) + 1} · {`•••${w.last3}`}
                </span>
                <span>chờ {mins(w.created_at, now)} phút</span>
              </button>
            ))}
          </div>
        )}
        {matches.length > 1 && chosen && (
          <button
            type="button"
            onClick={() => setPick(null)}
            className="w-full text-xs text-slate-300 underline"
          >
            Không phải lượt của tôi, chọn lại
          </button>
        )}
        {last3.length === 3 && matches.length === 0 && (
          <div className="rounded-2xl bg-white/10 p-5 text-center text-lg">
            Chưa thấy lượt nào với 3 số này. Quý khách hỏi quầy vé để đăng ký chờ nhé.
          </div>
        )}
        {mine && (
          <div className="rounded-3xl bg-linear-to-br from-amber-300 to-amber-500 text-slate-900 p-6 text-center shadow-xl">
            <div className="text-sm font-bold">LƯỢT CỦA QUÝ KHÁCH</div>
            <div className="text-8xl font-extrabold leading-none my-2">{idx + 1}</div>
            <div className="text-lg font-semibold">
              {mine.called
                ? 'Mời quý khách ra quầy mua vé và lên xe ngay!'
                : up.has(mine.seq)
                  ? 'Sắp tới lượt, quý khách chuẩn bị ra quầy nhé!'
                  : idx === 0
                    ? `Quý khách đứng đầu · đã chờ ${mins(mine.created_at, now)} phút`
                    : `Phía trước còn ${idx} khách · đã chờ ${mins(mine.created_at, now)} phút`}
            </div>
          </div>
        )}

        <div className="rounded-2xl bg-white/10 border border-white/15 p-4">
          <h2 className="font-extrabold text-lg text-amber-300 mb-2">Khách đang chờ ({rows.length})</h2>
          {rows.length === 0 ? (
            <p className="text-sm text-slate-300">Không có khách chờ, ra quầy mua vé là có xe đón ngay.</p>
          ) : (
            <ol className="space-y-1.5">
              {rows.slice(0, 30).map((w, i) => {
                const me = i === idx
                return (
                  <li
                    key={w.seq}
                    className={`flex items-center gap-3 rounded-xl px-3 py-2 ${me ? 'bg-amber-400 text-slate-900 font-bold' : 'bg-white/10'}`}
                  >
                    <span className="w-7 text-center font-extrabold">{i + 1}</span>
                    <span className="flex-1 tracking-widest text-lg">
                      {`•••${w.last3}`}
                      {me ? '  (bạn)' : ''}
                    </span>
                    <span className="text-sm">
                      {w.called
                        ? 'mời ra quầy'
                        : up.has(w.seq)
                          ? 'sắp tới lượt'
                          : `chờ ${mins(w.created_at, now)} phút`}
                    </span>
                  </li>
                )
              })}
            </ol>
          )}
        </div>
        {data && <CarsPanel data={data} now={now} />}
        <p className="text-center text-xs text-slate-300 pb-6">Trang tự cập nhật mỗi 15 giây.</p>
      </div>
    </div>
  )
}
