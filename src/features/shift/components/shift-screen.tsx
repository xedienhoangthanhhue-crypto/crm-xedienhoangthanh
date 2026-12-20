'use client'

import { useRouter } from 'next/navigation'
import { useMemo, useState } from 'react'
import { formatDate, formatTimeDate } from '@/shared/lib/format-datetime'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import {
  type Board,
  lateText,
  type PersonStatus,
  personStatus,
  ROLE_LABEL,
  STATUS_LABEL,
  sortPeople,
  summarize,
} from '../domain/shift'

const hm = (iso: string | null) => (iso ? formatTimeDate(iso).slice(0, 5) : '—')

const BADGE: Record<PersonStatus, string> = {
  chay: 'bg-sky-100 text-sky-800 ring-sky-300',
  cho: 'bg-emerald-100 text-emerald-800 ring-emerald-300',
  trong_ca: 'bg-emerald-100 text-emerald-800 ring-emerald-300',
  nghi: 'bg-amber-100 text-amber-800 ring-amber-300',
  da_ve: 'bg-slate-100 text-slate-700 ring-slate-300',
  vang: 'bg-rose-100 text-rose-800 ring-rose-300',
}

type Filter = 'all' | 'lai_xe' | 'ban_ve' | 'ky_thuat' | 'vang'
const FILTERS: { key: Filter; label: string }[] = [
  { key: 'all', label: 'Tất cả' },
  { key: 'lai_xe', label: 'Lái xe' },
  { key: 'ban_ve', label: 'Bán vé' },
  { key: 'ky_thuat', label: 'Kỹ thuật' },
  { key: 'vang', label: 'Chưa điểm danh' },
]

function Tile({ label, value, sub, tone }: { label: string; value: string; sub?: string; tone: string }) {
  return (
    <div className="bg-white rounded-xl border border-slate-200 shadow-xs p-4">
      <div className="text-[11px] font-bold uppercase tracking-wide text-slate-500">{label}</div>
      <div className={`text-3xl font-extrabold mt-1 ${tone}`}>{value}</div>
      {sub && <div className="text-xs text-slate-500 mt-1">{sub}</div>}
    </div>
  )
}

export function ShiftScreen({ board, basePath = '/ca-lam-viec' }: { board: Board; basePath?: string }) {
  const router = useRouter()
  useLiveRefresh(30000)
  const [filter, setFilter] = useState<Filter>('all')
  const s = useMemo(() => summarize(board.people), [board.people])
  const list = useMemo(() => {
    const sorted = sortPeople(board.people)
    if (filter === 'all') return sorted
    if (filter === 'vang') return sorted.filter((p) => personStatus(p) === 'vang')
    return sorted.filter((p) => p.role === filter)
  }, [board.people, filter])
  const carTotal = board.cars.length
  const isTeam = !!board.team

  return (
    <div className="space-y-6">
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-sm font-bold text-slate-900">
            {isTeam ? `${board.team} · ` : ''}Ca làm ngày {formatDate(board.day)}
          </h3>
          <p className="text-xs text-slate-500">
            Giờ vào ca chuẩn {board.start}. Màn tự cập nhật, chỉ để xem.
          </p>
        </div>
        <input
          type="date"
          aria-label="Chọn ngày"
          value={board.day}
          onChange={(e) => e.target.value && router.push(`${basePath}?ngay=${e.target.value}`)}
          className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
        />
      </div>

      <div className="grid grid-cols-2 lg:grid-cols-3 xl:grid-cols-6 gap-3">
        <Tile
          label="Đã điểm danh"
          value={`${s.present}/${s.expected}`}
          sub={`Lái xe ${s.drivers.present}/${s.drivers.expected} · Bán vé ${s.counters.present}/${s.counters.expected} · Kỹ thuật ${s.tech.present}/${s.tech.expected}`}
          tone="text-emerald-700"
        />
        <Tile
          label="Đang trong ca"
          value={String(s.inShift)}
          sub={`Đã ra ca ${s.left}`}
          tone="text-indigo-700"
        />
        <Tile
          label="Lái xe đang chạy"
          value={String(s.drivers.running)}
          sub={`Sẵn sàng ${s.drivers.waiting} · Tạm nghỉ ${s.drivers.resting}`}
          tone="text-sky-700"
        />
        {!isTeam && (
          <Tile
            label="Xe có người nhận"
            value={`${s.drivers.carsInUse}/${carTotal}`}
            sub={`${s.trips} chuyến trong ngày`}
            tone="text-slate-900"
          />
        )}
        <Tile
          label="Chưa điểm danh"
          value={String(s.absent)}
          sub="Chưa vào ca"
          tone={s.absent > 0 ? 'text-rose-700' : 'text-slate-900'}
        />
        <Tile
          label="Đi trễ"
          value={String(s.late)}
          sub={`Sau ${board.start}`}
          tone={s.late > 0 ? 'text-amber-700' : 'text-slate-900'}
        />
      </div>

      <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
        <div className="p-4 flex flex-wrap items-center justify-between gap-2">
          <h4 className="text-sm font-bold">Nhân viên trong ngày ({list.length})</h4>
          <div className="flex flex-wrap gap-2">
            {FILTERS.filter((f) => !isTeam || f.key === 'all' || f.key === 'vang').map((f) => (
              <button
                key={f.key}
                type="button"
                onClick={() => setFilter(f.key)}
                className={`px-3 py-1.5 rounded-full text-xs font-bold border ${
                  filter === f.key
                    ? 'bg-slate-900 text-white border-slate-900'
                    : 'bg-white text-slate-700 border-slate-300 hover:bg-slate-50'
                }`}
              >
                {f.label}
              </button>
            ))}
          </div>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-xs">
            <thead className="bg-slate-50 text-slate-500">
              <tr>
                <th className="text-left p-2">Nhân viên</th>
                <th className="text-left p-2">Chức vụ</th>
                <th className="text-left p-2">Giờ vào</th>
                <th className="text-left p-2">Giờ ra</th>
                <th className="text-left p-2">Đi xe</th>
                <th className="text-right p-2">Chuyến</th>
                <th className="text-left p-2">Trạng thái</th>
              </tr>
            </thead>
            <tbody>
              {list.length === 0 && (
                <tr>
                  <td colSpan={7} className="p-4 text-center text-slate-500">
                    Không có ai trong nhóm này
                  </td>
                </tr>
              )}
              {list.map((p) => {
                const st = personStatus(p)
                return (
                  <tr key={p.code} className="border-t border-slate-100">
                    <td className="p-2 font-semibold text-slate-900">
                      {p.name}
                      {p.team && <span className="ml-1 text-slate-500 font-normal">· {p.team}</span>}
                    </td>
                    <td className="p-2">{ROLE_LABEL[p.role] ?? p.role}</td>
                    <td className="p-2 whitespace-nowrap">
                      {hm(p.vao)}
                      {p.lateMin > 0 && !isTeam && (
                        <span className="ml-2 text-amber-700 font-bold">{lateText(p.lateMin)}</span>
                      )}
                    </td>
                    <td className="p-2 whitespace-nowrap">{hm(p.ra)}</td>
                    <td className="p-2 font-bold">{p.role === 'lai_xe' && p.car ? `Xe ${p.car}` : '—'}</td>
                    <td className="p-2 text-right">{p.role === 'lai_xe' ? p.trips : '—'}</td>
                    <td className="p-2">
                      <span
                        className={`inline-flex rounded-full px-3 py-1 text-xs font-bold ring-1 ${BADGE[st]}`}
                      >
                        {STATUS_LABEL[st]}
                      </span>
                    </td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        </div>
      </section>

      {!isTeam && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs p-4">
          <h4 className="text-sm font-bold mb-3">Xe và người đang đi ({carTotal} xe)</h4>
          <div className="grid grid-cols-2 md:grid-cols-4 xl:grid-cols-6 gap-2">
            {board.cars.map((c) => (
              <div
                key={c.code}
                className={`rounded-xl border p-3 ${
                  c.driver
                    ? c.state === 'dang_chay'
                      ? 'border-sky-300 bg-sky-50'
                      : 'border-emerald-300 bg-emerald-50'
                    : 'border-slate-200 bg-slate-50'
                }`}
              >
                <div className="text-base font-extrabold text-slate-900">Xe {c.code}</div>
                <div className="text-xs text-slate-600 truncate">{c.driver ?? 'Chưa có người nhận'}</div>
                <div className="text-[11px] mt-1 font-semibold text-slate-500">
                  {c.state === 'dang_chay' ? 'Đang chạy' : c.driver ? 'Có người nhận' : c.status}
                </div>
              </div>
            ))}
          </div>
        </section>
      )}
    </div>
  )
}
