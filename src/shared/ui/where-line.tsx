import type { CarWhere } from '../lib/car-where'

const TONE: Record<CarWhere['kind'], string> = {
  home: 'text-emerald-700',
  place: 'text-blue-800',
  away: 'text-slate-900',
  lost: 'text-rose-700',
}

/** Một dòng "📡 Đã về bãi Thái Hòa" / "📡 Còn cách bãi 610 m · đang chạy 15 km/h". */
export function WhereLine({ where, className = 'text-[12px]' }: { where: CarWhere; className?: string }) {
  return <div className={`font-extrabold ${className} ${TONE[where.kind]}`}>📡 {where.text}</div>
}
