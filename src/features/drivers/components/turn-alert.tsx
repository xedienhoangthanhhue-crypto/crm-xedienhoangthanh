import { Portal } from '@/shared/ui/portal'
import type { MyOrder } from '../domain/driver'
import { CustomerPhone } from './customer-phone'

type Props = {
  order: MyOrder | null
  pending: boolean
  /** iPhone/Zalo: dùng camera gốc của máy (input capture), còn lại mở camera trong trang. */
  native: boolean
  onOpenCamera: () => void
  onPickFile: (f: File) => void
  onPass: () => void
}

/** TỚI LƯỢT: phủ toàn màn hình màu vàng. KHÔNG hiện SĐT khách (AGENTS 13). */
export function TurnAlert({ order, pending, native, onOpenCamera, onPickFile, onPass }: Props) {
  return (
    <Portal>
      <div
        role="alertdialog"
        aria-modal="true"
        aria-label="Tới lượt"
        className="fixed inset-0 z-[60] bg-yellow-400 text-slate-900 flex flex-col p-5 pt-[calc(1.25rem+env(safe-area-inset-top))] pb-[calc(1.25rem+env(safe-area-inset-bottom))]"
      >
        <div className="text-center">
          <div className="text-5xl animate-pulse">🔔</div>
          <div className="text-4xl font-extrabold mt-2">TỚI LƯỢT!</div>
          <div className="text-sm font-semibold mt-1">Ra đón khách ngay</div>
        </div>
        <div className="flex-1 flex items-center">
          <div className="w-full rounded-2xl bg-white/80 p-4 text-lg space-y-1">
            <div className="font-extrabold">{order?.routeName || 'Đang tải đơn…'}</div>
            <div>
              👥 {order?.guests ?? '—'} khách · 🚗 {order?.vehicles ?? 1} xe
            </div>
            {order?.pickup ? <div>📍 {order.pickup}</div> : null}
            <div className="text-xs text-slate-600">Mã đơn {order?.code}</div>
          </div>
        </div>
        <div className="space-y-3">
          <CustomerPhone dark />
          {native ? (
            <label className="block w-full py-5 rounded-2xl text-2xl font-extrabold text-white bg-emerald-600 shadow-lg text-center">
              📷 CHỤP VÉ &amp; ĐÃ ĐÓN KHÁCH
              <input
                type="file"
                accept="image/*"
                capture="environment"
                disabled={pending}
                className="sr-only"
                onChange={(e) => {
                  const f = e.target.files?.[0]
                  e.target.value = ''
                  if (f) onPickFile(f)
                }}
              />
            </label>
          ) : (
            <button
              type="button"
              disabled={pending}
              onClick={onOpenCamera}
              className="w-full py-5 rounded-2xl text-2xl font-extrabold text-white bg-emerald-600 shadow-lg disabled:opacity-60"
            >
              📷 CHỤP VÉ &amp; ĐÃ ĐÓN KHÁCH
            </button>
          )}
          <p className="text-center text-xs font-semibold">Chụp rõ VÉ của khách trước khi chạy.</p>
          <button
            type="button"
            disabled={pending}
            onClick={onPass}
            className="w-full py-4 rounded-2xl text-lg font-bold bg-white/70 border-2 border-slate-900 disabled:opacity-60"
          >
            Nhường lượt (vắng / bận)
          </button>
        </div>
      </div>
    </Portal>
  )
}
