'use client'

import { useEffect, useState } from 'react'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { Modal } from '@/shared/ui/modal'
import { type Last, useCheckin, type Who } from './use-checkin'

/** Màn khác (VD Lái xe) gửi sự kiện này để mở hộp Điểm danh. */
export const OPEN_CHECKIN_EVENT = 'open-checkin'

/** Nút "📍 Điểm danh" trên header: lấy định vị trình duyệt, gửi lên; máy chủ tính khoảng cách và quyết định. */
export function CheckinButton({
  last,
  skipLocation = false,
  who,
}: {
  last: Last
  skipLocation?: boolean
  who?: Who
}) {
  const [open, setOpen] = useState(false)
  const [reason, setReason] = useState('')
  const {
    state,
    dist,
    distMsg,
    measuring,
    locating,
    pending,
    busy,
    measure,
    go,
    exit,
    cancelExit,
    confirmExit,
  } = useCheckin(last, skipLocation, who)

  // biome-ignore lint/correctness/useExhaustiveDependencies: measure chỉ dùng setState ổn định
  useEffect(() => {
    const onOpen = () => {
      setOpen(true)
      measure()
    }
    window.addEventListener(OPEN_CHECKIN_EVENT, onOpen)
    return () => window.removeEventListener(OPEN_CHECKIN_EVENT, onOpen)
  }, [])

  return (
    <>
      <button
        type="button"
        onClick={() => {
          setOpen(true)
          measure()
        }}
        className="px-4 min-h-11 sm:py-2 rounded-xl text-base font-extrabold whitespace-nowrap border-2 border-emerald-500 bg-emerald-50 text-emerald-800 hover:bg-emerald-100"
      >
        📍 Điểm danh
      </button>
      <Modal
        open={open}
        onClose={() => setOpen(false)}
        title="📍 ĐIỂM DANH"
        subtitle="Bãi xe Trần Văn Kỷ · Bãi xe Dịch vụ · Lái xe thêm: 46 Đinh Công Tráng · Quầy vé: trong Đại Nội"
      >
        <div className="space-y-3">
          <p className="text-xs text-slate-600">
            {state.kind
              ? `Lần gần nhất hôm nay: ${state.kind === 'vao' ? 'vào ca' : 'ra ca'} lúc ${formatDateTime(state.at)}`
              : 'Hôm nay bạn chưa điểm danh.'}
          </p>
          <div
            role="status"
            className={`rounded-xl border-2 p-3 text-sm ${
              dist
                ? dist.ok
                  ? 'border-emerald-400 bg-emerald-50'
                  : 'border-rose-400 bg-rose-50'
                : 'border-slate-200 bg-slate-50'
            }`}
          >
            {skipLocation && (
              <span className="font-bold text-emerald-700">
                ✅ Tài khoản thử: không cần định vị, bấm Vào ca / Ra ca là được
              </span>
            )}
            {!skipLocation && measuring && (
              <span className="block animate-pulse text-base font-extrabold text-slate-700">
                📡 Đang load định vị, chờ vài giây…
              </span>
            )}
            {!skipLocation && !measuring && dist && (
              <>
                <div className="font-bold text-slate-900">
                  📏 Bạn đang cách {dist.place} khoảng {dist.distanceM.toLocaleString('vi-VN')} m
                </div>
                <div className={dist.ok ? 'font-bold text-emerald-700' : 'font-bold text-rose-700'}>
                  {dist.ok
                    ? `✅ Trong phạm vi ${dist.radiusM} m, điểm danh được`
                    : `❌ Cần lại gần thêm khoảng ${dist.needM.toLocaleString('vi-VN')} m (phải trong ${dist.radiusM} m)`}
                </div>
              </>
            )}
            {!skipLocation && !measuring && !dist && (
              <span className="text-rose-700">{distMsg || 'Chưa đo được khoảng cách.'}</span>
            )}
            {!skipLocation && !measuring && dist && distMsg && <div className="text-rose-700">{distMsg}</div>}
            {!skipLocation && (
              <button
                type="button"
                disabled={measuring}
                onClick={measure}
                className="mt-2 px-3 py-1.5 rounded-lg bg-white border border-slate-300 text-xs font-bold text-slate-800 disabled:opacity-50"
              >
                🔄 Đo lại
              </button>
            )}
          </div>
          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              disabled={busy || state.kind === 'vao'}
              onClick={() => go('vao', () => setOpen(false))}
              className="py-3 rounded-xl font-bold text-white bg-emerald-600 disabled:opacity-50"
            >
              {locating ? '📡 Đang lấy định vị…' : pending ? 'Đang ghi…' : 'Vào ca'}
            </button>
            <button
              type="button"
              disabled={busy || state.kind === 'ra'}
              onClick={() => go('ra', () => setOpen(false))}
              className="py-3 rounded-xl font-bold text-white bg-slate-700 disabled:opacity-50"
            >
              {locating ? '📡 Đang lấy định vị…' : pending ? 'Đang ghi…' : 'Ra ca'}
            </button>
          </div>
          {exit && (
            <div role="alert" className="rounded-xl border-2 border-amber-400 bg-amber-50 p-3 space-y-2">
              <div className="text-sm font-bold text-amber-900">{exit.message}</div>
              <div className="text-xs text-amber-900">
                Vẫn ra ca được, nhưng phải ghi lý do. Đây chỉ là NGOẠI LỆ vài lần, từ lần sau phải ra ca đúng
                bãi.
              </div>
              <textarea
                value={reason}
                onChange={(e) => setReason(e.target.value)}
                rows={2}
                maxLength={200}
                placeholder="Lý do ra ca ngoài phạm vi (vd: đưa khách về khách sạn)"
                className="w-full rounded-lg border border-amber-300 p-2 text-sm"
              />
              <div className="grid grid-cols-2 gap-2">
                <button
                  type="button"
                  disabled={busy}
                  onClick={() => confirmExit(reason, () => setOpen(false))}
                  className="py-2 rounded-lg font-bold text-white bg-slate-700 disabled:opacity-50"
                >
                  {pending ? 'Đang ghi…' : 'Xác nhận ra ca'}
                </button>
                <button
                  type="button"
                  onClick={cancelExit}
                  className="py-2 rounded-lg font-bold border border-slate-300 bg-white"
                >
                  Hủy
                </button>
              </div>
            </div>
          )}
          <p className="text-xs text-slate-600">
            Ra ca ngoài bãi điểm danh vẫn được nhưng phải ghi lý do và chỉ là ngoại lệ vài lần. Vào ca thì vẫn
            phải đứng đúng bãi.
          </p>
        </div>
      </Modal>
    </>
  )
}
