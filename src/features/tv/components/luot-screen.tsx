'use client'

import { useEffect, useState } from 'react'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { freeCarsFor, nextUp, type Picked, pick, resolvePicked } from '../domain/turn'
import type { TvData } from '../server'
import { CarsPanel } from './cars-panel'

const KEY = 'ht_luot'
const NONE: Picked = { text: '', key: '', byNumber: false }

function readSaved(): Picked {
  try {
    const v = JSON.parse(localStorage.getItem(KEY) ?? 'null') as Partial<Picked> | null
    return v ? { text: String(v.text ?? ''), key: String(v.key ?? ''), byNumber: v.byNumber === true } : NONE
  } catch {
    return NONE
  }
}
const mins = (from: string, now: number) => Math.max(0, Math.floor((now - new Date(from).getTime()) / 60000))

/**
 * Khách quét QR trên tivi: gõ số điện thoại hoặc số thứ tự đang đứng (số tự dồn lên khi người trước đã mua vé).
 * Dữ liệu chỉ có số thứ tự + 3 số cuối SĐT, lọc ngay trên máy khách.
 */
export function LuotScreen({ data }: { data: TvData | null }) {
  useLiveRefresh(15000)
  const [saved, setSaved] = useState<Picked>(NONE)
  useEffect(() => {
    setSaved(readSaved())
  }, [])
  const keep = (p: Picked) => {
    setSaved(p)
    localStorage.setItem(KEY, JSON.stringify(p))
  }
  const now = data ? new Date(data.now).getTime() : Date.now()
  const rows = data?.waitlist ?? []
  // Gõ số thứ tự, 3 số cuối, số che hoặc đủ số: kiểu nào cũng ra. Trùng thì khách bấm vào dòng của mình.
  const matches = resolvePicked(rows, saved)
  const mine = matches.length === 1 ? matches[0] : null
  const idx = mine ? rows.findIndex((w) => w.key === mine.key) : -1
  const text = saved.byNumber && mine ? String(mine.seq) : saved.text
  const set = (v: string) => keep(pick(rows, v.replace(/[^\d*+ ]/g, '').slice(0, 16)))
  const up = data ? nextUp(rows, freeCarsFor(data.ready, data.tickets.length)) : new Set<number>()

  return (
    <div className="min-h-screen bg-linear-to-b from-blue-950 to-slate-900 text-white p-5 flex flex-col items-center">
      <div className="w-full max-w-md space-y-5 pt-6">
        <div className="text-center">
          <div className="text-amber-300 font-bold tracking-widest text-xs">XE ĐIỆN HOÀNG THÀNH · HUẾ</div>
          <h1 className="text-3xl font-extrabold mt-1">Xem lượt chờ xe</h1>
          <div className="text-sm text-slate-300">Queue status · Foreign guests: enter your queue number</div>
        </div>
        <label className="block rounded-2xl bg-white/10 border border-white/15 p-4">
          <span className="text-sm text-slate-200">
            Nhập số điện thoại (đủ số hay 3 số cuối đều được) hoặc số thứ tự đang đứng
          </span>
          <input
            inputMode="numeric"
            value={text}
            onChange={(e) => set(e.target.value)}
            placeholder="VD: 12 hoặc 727"
            className="mt-2 w-full rounded-xl bg-white text-slate-900 text-center text-3xl font-extrabold py-3"
          />
        </label>

        {text && matches.length === 0 && (
          <div className="rounded-2xl bg-white/10 p-5 text-center text-lg">
            {saved.key ? 'Quý khách không còn' : `Không thấy "${text}"`} trong hàng chờ. Có thể quý khách đã
            được gọi mua vé, hoặc nhập nhầm. Quý khách hỏi quầy vé giúp nhé.
          </div>
        )}
        {matches.length > 1 && (
          <div className="rounded-2xl bg-white/10 border border-amber-300/50 p-4 text-center">
            Có {matches.length} khách cùng đuôi số này. Quý khách <b>bấm vào dòng của mình</b> trong danh sách
            bên dưới.
          </div>
        )}
        {mine && (
          <div className="rounded-3xl bg-linear-to-br from-amber-300 to-amber-500 text-slate-900 p-6 text-center shadow-xl">
            <div className="text-sm font-bold">QUÝ KHÁCH ĐỨNG THỨ</div>
            <div className="text-8xl font-extrabold leading-none my-2">{idx + 1}</div>
            <div className="text-lg font-semibold">
              {mine.called
                ? 'Mời quý khách ra quầy mua vé và lên xe ngay! · Please come to the counter now!'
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
              {rows.slice(0, 30).map((w) => {
                const me = w.key === mine?.key
                const hit = matches.some((m) => m.key === w.key)
                return (
                  <li key={w.key}>
                    <button
                      type="button"
                      onClick={() => keep({ text: String(w.seq), key: w.key, byNumber: true })}
                      className={`w-full text-left flex items-center gap-3 rounded-xl px-3 py-2 ${me ? 'bg-amber-400 text-slate-900 font-bold' : hit ? 'bg-amber-400/30 ring-2 ring-amber-300' : 'bg-white/10'}`}
                    >
                      <span className="w-10 text-center font-extrabold">#{w.seq}</span>
                      <span className={`flex-1 min-w-0 text-lg ${w.mask ? 'tracking-widest' : ''}`}>
                        {w.mask || (w.foreign ? 'Khách nước ngoài · Foreign guest' : `•••${w.last3}`)}
                        {me ? '  (bạn)' : ''}
                      </span>
                      <span className="text-sm">
                        {w.called
                          ? 'mời ra quầy'
                          : up.has(w.seq)
                            ? 'sắp tới lượt'
                            : `chờ ${mins(w.created_at, now)} phút`}
                      </span>
                    </button>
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
