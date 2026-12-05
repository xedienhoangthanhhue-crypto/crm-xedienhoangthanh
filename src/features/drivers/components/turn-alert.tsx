import { useState } from 'react'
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
  /** Không chụp được vé: đã đón khách, kèm lý do. */
  onSkip: (reason: string) => void
}

const QUICK_REASONS = [
  'Điện thoại hết pin / hỏng camera',
  'Khách không có vé (mất / đặt qua HDV)',
  'Trời mưa, không chụp được',
]

/** TỚI LƯỢT: phủ toàn màn hình màu vàng. KHÔNG hiện SĐT khách (AGENTS 13). */
export function TurnAlert({ order, pending, native, onOpenCamera, onPickFile, onPass, onSkip }: Props) {
  const [skipping, setSkipping] = useState(false)
  const [reason, setReason] = useState('')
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
          {skipping ? (
            <div className="rounded-2xl bg-white/90 border-2 border-slate-900 p-3 space-y-2">
              <div className="text-sm font-extrabold">Vì sao không chụp được vé?</div>
              <div className="flex flex-wrap gap-1.5">
                {QUICK_REASONS.map((q) => (
                  <button
                    key={q}
                    type="button"
                    onClick={() => setReason(q)}
                    className="px-2.5 py-1.5 rounded-lg border border-slate-400 bg-white text-xs font-semibold"
                  >
                    {q}
                  </button>
                ))}
              </div>
              <input
                value={reason}
                maxLength={200}
                onChange={(e) => setReason(e.target.value)}
                className="w-full px-3 py-2 rounded-xl border border-slate-400 text-sm"
                placeholder="Gõ lý do (bắt buộc)"
                aria-label="Lý do không chụp được vé"
              />
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={() => setSkipping(false)}
                  className="flex-1 py-2.5 rounded-xl border border-slate-400 bg-white font-bold text-sm"
                >
                  Quay lại
                </button>
                <button
                  type="button"
                  disabled={pending || reason.trim().length < 3}
                  onClick={() => onSkip(reason.trim())}
                  className="flex-[2] py-2.5 rounded-xl bg-slate-900 text-white font-extrabold text-sm disabled:opacity-50"
                >
                  ĐÃ ĐÓN KHÁCH (không có ảnh vé)
                </button>
              </div>
              <p className="text-[11px] text-slate-600">Lý do được ghi lại và hiện cho điều hành kiểm tra.</p>
            </div>
          ) : (
            <button
              type="button"
              disabled={pending}
              onClick={() => setSkipping(true)}
              className="w-full py-2 text-sm font-bold underline"
            >
              Không chụp được vé?
            </button>
          )}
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
