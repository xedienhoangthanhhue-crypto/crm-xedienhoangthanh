'use client'

export function ShowMore({ remaining, onMore }: { remaining: number; onMore: () => void }) {
  if (remaining <= 0) return null
  return (
    <button
      type="button"
      onClick={onMore}
      className="w-full min-h-11 rounded-xl border border-slate-300 bg-white text-sm font-semibold text-slate-700 hover:bg-slate-50"
    >
      Xem thêm ({remaining} dòng nữa)
    </button>
  )
}
