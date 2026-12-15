'use client'

import { useRouter } from 'next/navigation'
import { useEffect, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { checkinAction, checkinDistanceAction, type DistanceResult } from '../actions'

type Last = { kind: 'vao' | 'ra' | null; at: string | null }

/** Màn khác (VD Lái xe) gửi sự kiện này để mở hộp Điểm danh. */
export const OPEN_CHECKIN_EVENT = 'open-checkin'

/** Nút "📍 Điểm danh" trên header: lấy định vị trình duyệt, gửi lên; máy chủ tính khoảng cách và quyết định. */
export function CheckinButton({ last, skipLocation = false }: { last: Last; skipLocation?: boolean }) {
  const toast = useToast()
  const router = useRouter()
  const [open, setOpen] = useState(false)
  const [pending, start] = useTransition()
  const [state, setState] = useState<Last>(last)
  const [locating, setLocating] = useState(false)
  const [dist, setDist] = useState<DistanceResult | null>(null)
  const [distMsg, setDistMsg] = useState('')
  const [measuring, setMeasuring] = useState(false)

  // biome-ignore lint/correctness/useExhaustiveDependencies: measure chỉ dùng setState ổn định
  useEffect(() => {
    const onOpen = () => {
      setOpen(true)
      measure()
    }
    window.addEventListener(OPEN_CHECKIN_EVENT, onOpen)
    return () => window.removeEventListener(OPEN_CHECKIN_EVENT, onOpen)
  }, [])

  /** Đo khoảng cách tới bãi điểm danh gần nhất (máy chủ tính). Chưa ghi điểm danh. */
  function measure() {
    if (skipLocation) return
    if (!navigator.geolocation) {
      setDistMsg('Trình duyệt không hỗ trợ định vị')
      return
    }
    setMeasuring(true)
    setDistMsg('')
    navigator.geolocation.getCurrentPosition(
      async (pos) => {
        const res = await safeAction(
          checkinDistanceAction({ lat: pos.coords.latitude, lng: pos.coords.longitude }),
        )
        setMeasuring(false)
        if (res.ok) setDist(res.data)
        else setDistMsg(res.error)
      },
      () => {
        setMeasuring(false)
        setDistMsg('Không lấy được vị trí. Hãy cho phép định vị cho trang này rồi bấm Đo lại')
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    )
  }

  function submit(kind: 'vao' | 'ra', lat: number, lng: number, accuracy: number | null) {
    start(async () => {
      const res = await safeAction(checkinAction({ kind, lat, lng, accuracy }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setState({ kind: res.data.kind, at: res.data.at })
      const late = res.data.lateMin > 0 ? ` · trễ ${res.data.lateMin} phút` : ''
      toast(
        `${kind === 'vao' ? 'Đã vào ca' : 'Đã ra ca'} tại ${res.data.place}${late}`,
        res.data.lateMin > 0 ? 'warning' : 'success',
      )
      setOpen(false)
      router.refresh()
    })
  }

  function go(kind: 'vao' | 'ra') {
    // Tài khoản thử: máy chủ bỏ qua định vị, không cần hỏi GPS
    if (skipLocation) {
      submit(kind, 0, 0, null)
      return
    }
    if (!navigator.geolocation) {
      toast('Trình duyệt không hỗ trợ định vị', 'error')
      return
    }
    setLocating(true)
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setLocating(false)
        submit(
          kind,
          pos.coords.latitude,
          pos.coords.longitude,
          Number.isFinite(pos.coords.accuracy) ? Math.round(pos.coords.accuracy) : null,
        )
      },
      () => {
        setLocating(false)
        toast('Không lấy được vị trí. Hãy cho phép định vị cho trang này rồi thử lại', 'error')
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    )
  }

  const busy = pending || locating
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
        subtitle="Bãi xe Trần Văn Kỳ · Bãi xe Dịch vụ · Quầy vé: trong Đại Nội"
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
              onClick={() => go('vao')}
              className="py-3 rounded-xl font-bold text-white bg-emerald-600 disabled:opacity-50"
            >
              {locating ? '📡 Đang lấy định vị…' : pending ? 'Đang ghi…' : 'Vào ca'}
            </button>
            <button
              type="button"
              disabled={busy || state.kind === 'ra'}
              onClick={() => go('ra')}
              className="py-3 rounded-xl font-bold text-white bg-slate-700 disabled:opacity-50"
            >
              {locating ? '📡 Đang lấy định vị…' : pending ? 'Đang ghi…' : 'Ra ca'}
            </button>
          </div>
        </div>
      </Modal>
    </>
  )
}
