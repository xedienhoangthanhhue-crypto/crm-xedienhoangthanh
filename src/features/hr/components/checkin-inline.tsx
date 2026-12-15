'use client'

import { useEffect } from 'react'
import { type Last, useCheckin } from './use-checkin'

/**
 * Khối "VÀO CA" ở màn Lái xe: một màn duy nhất, đủ thông tin (đang load định vị → khoảng cách tới bãi) và bấm là vào ca luôn.
 * Máy chủ vẫn là nơi quyết định có điểm danh được hay không.
 */
export function CheckinInline({ last, skipLocation = false }: { last: Last; skipLocation?: boolean }) {
  const { dist, distMsg, measuring, locating, pending, busy, measure, go } = useCheckin(last, skipLocation)

  // biome-ignore lint/correctness/useExhaustiveDependencies: đo một lần khi mở màn
  useEffect(() => {
    measure()
  }, [])

  const ok = dist?.ok === true
  const far = dist !== null && !dist.ok
  return (
    <div className="rounded-3xl border-4 border-emerald-500 bg-emerald-50 px-4 py-8 space-y-4 text-center min-h-[60vh] flex flex-col justify-center">
      <div className="text-base font-bold text-emerald-900">Bạn chưa vào ca hôm nay</div>

      <div
        role="status"
        className={`rounded-2xl border-2 p-3 text-sm ${
          skipLocation || ok
            ? 'border-emerald-400 bg-white'
            : far || distMsg
              ? 'border-rose-400 bg-rose-50'
              : 'border-slate-300 bg-white'
        }`}
      >
        {skipLocation && (
          <div className="font-bold text-emerald-700">✅ Tài khoản thử: không cần định vị</div>
        )}
        {!skipLocation && measuring && (
          <div className="animate-pulse text-base font-extrabold text-slate-700">
            📡 Đang load định vị, chờ vài giây…
          </div>
        )}
        {!skipLocation && !measuring && dist && (
          <>
            <div className="font-bold text-slate-900">
              📏 Bạn đang cách {dist.place} khoảng {dist.distanceM.toLocaleString('vi-VN')} m
            </div>
            <div className={ok ? 'font-bold text-emerald-700' : 'font-bold text-rose-700'}>
              {ok
                ? `✅ Trong phạm vi ${dist.radiusM} m, vào ca được`
                : `❌ Cần lại gần thêm khoảng ${dist.needM.toLocaleString('vi-VN')} m (phải trong ${dist.radiusM} m)`}
            </div>
          </>
        )}
        {!skipLocation && !measuring && !dist && (
          <div className="font-bold text-rose-700">{distMsg || 'Chưa đo được khoảng cách.'}</div>
        )}
        {!skipLocation && !measuring && (
          <button
            type="button"
            onClick={measure}
            className="mt-2 px-3 py-1.5 rounded-lg bg-white border border-slate-300 text-xs font-bold text-slate-800"
          >
            🔄 Đo lại
          </button>
        )}
      </div>

      <button
        type="button"
        disabled={busy}
        onClick={() => go('vao')}
        className="w-full rounded-3xl bg-emerald-600 py-12 text-5xl font-black tracking-wide text-white shadow-lg active:scale-95 disabled:opacity-60"
      >
        {locating ? '📡 Đang lấy định vị…' : pending ? 'Đang ghi…' : '📍 VÀO CA'}
      </button>
      <div className="text-sm text-emerald-900">Vào ca xong mới chọn được xe</div>
    </div>
  )
}
