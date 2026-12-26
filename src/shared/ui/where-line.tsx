import type { CarWhere } from '../lib/car-where'

const TONE: Record<CarWhere['kind'], string> = {
  home: 'text-emerald-700',
  place: 'text-blue-800',
  away: 'text-slate-900',
  lost: 'text-rose-700',
}

/** Một dòng "📡 Đã về bãi Thái Hòa" / "📡 Còn cách bãi 610 m · đang chạy 15 km/h". `where` null = GPS không gửi về xe này. */
export function WhereLine({
  where,
  className = 'text-[12px]',
}: {
  where: CarWhere | null
  className?: string
}) {
  if (!where)
    return <div className={`font-bold ${className} text-slate-500`}>📡 Không thấy xe này trên GPS</div>
  return <div className={`font-extrabold ${className} ${TONE[where.kind]}`}>📡 {where.text}</div>
}
