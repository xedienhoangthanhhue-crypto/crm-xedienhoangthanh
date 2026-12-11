'use client'

import { useEffect, useState } from 'react'
import { returningMinutes } from '@/features/dispatch'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import type { TvData } from '../server'

const mins = (from: string, now: number) => Math.max(0, Math.floor((now - new Date(from).getTime()) / 60000))
const tag = (last3: string) => (last3 ? `***${last3}` : '—')

export function TvScreen({ data }: { data: TvData | null }) {
  useLiveRefresh(15000)
  const [now, setNow] = useState(() => (data ? new Date(data.now).getTime() : Date.now()))
  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 30000)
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
    <div className="min-h-screen bg-slate-900 text-white p-6 grid grid-cols-1 lg:grid-cols-3 gap-6">
      <section className="lg:col-span-2 space-y-4">
        <h1 className="text-4xl font-extrabold text-amber-300">Khách đang chờ xe</h1>
        {data.tickets.length === 0 ? (
          <p className="text-2xl text-slate-300">Không có khách chờ. Mời quý khách mua vé.</p>
        ) : (
          <ol className="space-y-3">
            {data.tickets.slice(0, 12).map((t, i) => {
              const m = mins(t.created_at, now)
              return (
                <li
                  key={t.created_at + t.last3}
                  className="flex items-center gap-5 rounded-2xl bg-slate-800 px-6 py-4"
                >
                  <span className="size-16 rounded-xl bg-amber-400 text-slate-900 text-4xl font-extrabold flex items-center justify-center">
                    {i + 1}
                  </span>
                  <span className="text-4xl font-bold tracking-widest flex-1">{tag(t.last3)}</span>
                  <span
                    className={`text-4xl font-extrabold ${m >= 10 ? 'text-rose-400' : m >= 5 ? 'text-amber-300' : 'text-emerald-300'}`}
                  >
                    Chờ {m} phút
                  </span>
                </li>
              )
            })}
          </ol>
        )}
        {data.tickets.length > 12 && (
          <p className="text-xl text-slate-300">… và {data.tickets.length - 12} khách nữa</p>
        )}
      </section>

      <aside className="space-y-6">
        <div>
          <h2 className="text-3xl font-extrabold text-emerald-300 mb-3">Xe sắp về bãi</h2>
          {returning.length === 0 ? (
            <p className="text-xl text-slate-300">Chưa có xe đang về</p>
          ) : (
            <ul className="space-y-2">
              {returning.slice(0, 8).map((c) => (
                <li
                  key={c.car}
                  className="flex items-center justify-between rounded-xl bg-slate-800 px-5 py-3 text-2xl"
                >
                  <span className="font-extrabold">Xe {c.car}</span>
                  <span className="text-amber-300 font-bold">🔙 trả khách {c.back} phút trước</span>
                </li>
              ))}
            </ul>
          )}
          <p className="mt-3 text-2xl">
            Xe sẵn sàng tại bến: <b className="text-emerald-300">{data.ready}</b>
          </p>
        </div>

        {data.waitlist.length > 0 && (
          <div>
            <h2 className="text-3xl font-extrabold text-sky-300 mb-3">Đăng ký chờ</h2>
            <ul className="space-y-2">
              {data.waitlist.slice(0, 8).map((w) => (
                <li
                  key={w.seq}
                  className="flex items-center gap-4 rounded-xl bg-slate-800 px-5 py-3 text-2xl"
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
      </aside>
    </div>
  )
}
