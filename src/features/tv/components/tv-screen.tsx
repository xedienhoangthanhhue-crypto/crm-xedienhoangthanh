'use client'

import { useEffect, useState } from 'react'
import { returningMinutes } from '@/features/dispatch'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { qrPath } from '@/shared/lib/qr-path'
import type { TvData } from '../server'

const mins = (from: string, now: number) => Math.max(0, Math.floor((now - new Date(from).getTime()) / 60000))
const tag = (last3: string) => (last3 ? `•••${last3}` : '—')
const waitColor = (m: number) => (m >= 10 ? 'text-rose-400' : m >= 5 ? 'text-amber-300' : 'text-emerald-300')
const clock = (ms: number) =>
  new Intl.DateTimeFormat('vi-VN', {
    hour: '2-digit',
    minute: '2-digit',
    timeZone: 'Asia/Ho_Chi_Minh',
  }).format(ms)

function Qr({ url }: { url: string }) {
  const { size, d } = qrPath(url)
  return (
    <svg
      viewBox={`-2 -2 ${size + 4} ${size + 4}`}
      className="w-full h-auto bg-white rounded-xl"
      role="img"
      aria-label="Mã QR xem lượt chờ"
    >
      <path d={d} fill="#0f172a" shapeRendering="crispEdges" />
    </svg>
  )
}

export function TvScreen({ data }: { data: TvData | null }) {
  useLiveRefresh(15000)
  const [now, setNow] = useState(() => (data ? new Date(data.now).getTime() : Date.now()))
  const [origin, setOrigin] = useState('')
  useEffect(() => {
    setOrigin(window.location.origin)
    const t = setInterval(() => setNow(Date.now()), 20000)
    return () => clearInterval(t)
  }, [])
  useEffect(() => {
    if (data) setNow(new Date(data.now).getTime())
  }, [data])
  if (!data) return <div className="min-h-screen bg-slate-900 text-white p-10 text-3xl">Đang tải…</div>

  const returning = data.returning
    .map((c) => ({ car: c.car, back: returningMinutes(c.location ?? '', now) }))
    .filter((c): c is { car: string; back: number } => c.back !== null)
    .sort((a, b) => b.back - a.back)

  return (
    <div className="min-h-screen text-white p-6 lg:p-8 bg-linear-to-br from-slate-950 via-blue-950 to-slate-900">
      <header className="flex items-center justify-between mb-6">
        <div>
          <div className="text-amber-300 font-bold tracking-widest text-sm lg:text-base">
            XE ĐIỆN HOÀNG THÀNH · HUẾ
          </div>
          <h1 className="text-4xl lg:text-5xl font-extrabold">Lượt chờ xe</h1>
        </div>
        <div className="text-5xl lg:text-6xl font-extrabold tabular-nums text-white/90">{clock(now)}</div>
      </header>

      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
        <section className="lg:col-span-7 space-y-3">
          <h2 className="text-2xl lg:text-3xl font-bold text-amber-300">
            Khách đang chờ xe ({data.tickets.length})
          </h2>
          {data.tickets.length === 0 ? (
            <div className="rounded-3xl bg-white/5 border border-white/10 p-10 text-3xl text-slate-200">
              Hiện không có khách chờ. Mời quý khách mua vé, xe sẽ đón ngay.
            </div>
          ) : (
            <ol className="space-y-3">
              {data.tickets.slice(0, 10).map((t, i) => {
                const m = mins(t.created_at, now)
                return (
                  <li
                    key={t.created_at + t.last3}
                    className={`flex items-center gap-5 rounded-3xl border px-5 py-4 ${
                      i < data.ready
                        ? 'bg-emerald-500/15 border-emerald-400/50'
                        : 'bg-white/5 border-white/10'
                    }`}
                  >
                    <span className="size-16 shrink-0 rounded-2xl bg-linear-to-br from-amber-300 to-amber-500 text-slate-900 text-4xl font-extrabold flex items-center justify-center shadow-lg">
                      {i + 1}
                    </span>
                    <span className="text-4xl lg:text-5xl font-bold tracking-widest flex-1">
                      {tag(t.last3)}
                    </span>
                    {i < data.ready ? (
                      <span className="text-3xl font-extrabold text-emerald-300">Sắp được đón</span>
                    ) : (
                      <span className={`text-3xl lg:text-4xl font-extrabold tabular-nums ${waitColor(m)}`}>
                        {m} phút
                      </span>
                    )}
                  </li>
                )
              })}
            </ol>
          )}
          {data.tickets.length > 10 && (
            <p className="text-xl text-slate-300">… và {data.tickets.length - 10} khách nữa</p>
          )}
        </section>

        <aside className="lg:col-span-5 space-y-6">
          <div className="rounded-3xl bg-white/5 border border-white/10 p-5">
            <h2 className="text-2xl lg:text-3xl font-bold text-emerald-300 mb-3">Xe sắp về bãi</h2>
            {returning.length === 0 ? (
              <p className="text-xl text-slate-300">Chưa có xe đang về</p>
            ) : (
              <ul className="space-y-2">
                {returning.slice(0, 6).map((c) => (
                  <li
                    key={c.car}
                    className="flex items-center justify-between rounded-2xl bg-white/10 px-4 py-3 text-2xl"
                  >
                    <span className="font-extrabold">Xe {c.car}</span>
                    <span className="text-amber-300 font-bold">🔙 trả khách {c.back} phút trước</span>
                  </li>
                ))}
              </ul>
            )}
            <p className="mt-4 text-2xl">
              Xe sẵn sàng tại bến: <b className="text-emerald-300 text-4xl">{data.ready}</b>
            </p>
          </div>

          <div className="rounded-3xl bg-white/5 border border-white/10 p-5">
            <h2 className="text-2xl lg:text-3xl font-bold text-sky-300 mb-3">
              Xe đang chạy ({data.running.length})
            </h2>
            {data.running.length === 0 ? (
              <p className="text-xl text-slate-300">Chưa có xe nào đang chạy</p>
            ) : (
              <ul className="grid grid-cols-2 gap-2">
                {data.running.slice(0, 10).map((c) => (
                  <li
                    key={c.car}
                    className="flex items-center justify-between rounded-2xl bg-white/10 px-4 py-3 text-2xl"
                  >
                    <span className="font-extrabold">Xe {c.car}</span>
                    <span className="text-slate-200 text-xl">
                      {c.started_at ? `${mins(c.started_at, now)} phút` : 'đang chạy'}
                    </span>
                  </li>
                ))}
              </ul>
            )}
          </div>

          {data.waitlist.length > 0 && (
            <div className="rounded-3xl bg-white/5 border border-white/10 p-5">
              <h2 className="text-2xl lg:text-3xl font-bold text-sky-300 mb-3">Đăng ký chờ</h2>
              <ul className="space-y-2">
                {data.waitlist.slice(0, 6).map((w) => (
                  <li
                    key={w.seq}
                    className="flex items-center gap-4 rounded-2xl bg-white/10 px-4 py-3 text-2xl"
                  >
                    <span className="font-extrabold text-sky-300">#{w.seq}</span>
                    <span className="flex-1 tracking-widest">{tag(w.last3)}</span>
                    <span className={w.called ? 'text-emerald-300 font-bold' : 'text-slate-300'}>
                      {w.called ? 'Mời ra quầy' : `${mins(w.created_at, now)} phút`}
                    </span>
                  </li>
                ))}
              </ul>
            </div>
          )}

          {origin && (
            <div className="rounded-3xl bg-white/5 border border-white/10 p-5 flex items-center gap-5">
              <div className="w-36 shrink-0">
                <Qr url={`${origin}/luot`} />
              </div>
              <div className="text-xl lg:text-2xl leading-snug">
                <b className="text-amber-300">Quét mã QR</b> để xem lượt của mình ngay trên điện thoại. Quý
                khách cứ ngồi nghỉ, tới lượt sẽ có báo.
              </div>
            </div>
          )}
        </aside>
      </div>
    </div>
  )
}
