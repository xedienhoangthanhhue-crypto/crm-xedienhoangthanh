import { Portal } from '@/shared/ui/portal'
import type { MyOrder } from '../domain/driver'
import { CustomerPhone } from './customer-phone'

type Props = {
  order: MyOrder | null
  pending: boolean
  onScan: () => void
  onPass: () => void
  /** Quầy đã bấm "Cho xe chạy" vì không quét được vé. */
  onStartAllowed: () => void
}

/** TỚI LƯỢT: phủ toàn màn hình màu vàng. KHÔNG hiện SĐT khách (AGENTS 13). */
export function TurnAlert({ order, pending, onScan, onPass, onStartAllowed }: Props) {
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
          <button
            type="button"
            disabled={pending}
            onClick={onScan}
            className="w-full py-5 rounded-2xl text-2xl font-extrabold text-white bg-emerald-600 shadow-lg disabled:opacity-60"
          >
            🔳 QUÉT VÉ &amp; BẮT ĐẦU
          </button>
          <p className="text-center text-xs font-semibold">Khách lên xe, quét mã QR ở cuối vé.</p>
          <button
            type="button"
            disabled={pending}
            onClick={onStartAllowed}
            className="w-full py-2 text-sm font-bold underline"
          >
            Không quét được? Nhờ quầy bấm “Cho xe chạy”, rồi bấm vào đây
          </button>
          <button
            type="button"
            disabled={pending}
            onClick={onPass}
            className="w-full py-4 rounded-2xl text-lg font-bold bg-white/70 border-2 border-slate-900 disabled:opacity-60"
          >
            Không đón được (vắng / bận) — trả đơn về quầy
          </button>
        </div>
      </div>
    </Portal>
  )
}
