'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { checkinAction } from '../actions'

type Last = { kind: 'vao' | 'ra' | null; at: string | null }

/** Nút "📍 Điểm danh" trên header: lấy định vị trình duyệt, gửi lên; máy chủ tính khoảng cách và quyết định. */
export function CheckinButton({ last }: { last: Last }) {
  const toast = useToast()
  const [open, setOpen] = useState(false)
  const [pending, start] = useTransition()
  const [state, setState] = useState<Last>(last)
  const [locating, setLocating] = useState(false)

  function go(kind: 'vao' | 'ra') {
    if (!navigator.geolocation) {
      toast('Trình duyệt không hỗ trợ định vị', 'error')
      return
    }
    setLocating(true)
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        setLocating(false)
        start(async () => {
          const res = await safeAction(
            checkinAction({
              kind,
              lat: pos.coords.latitude,
              lng: pos.coords.longitude,
              accuracy: Number.isFinite(pos.coords.accuracy) ? Math.round(pos.coords.accuracy) : null,
            }),
          )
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
        })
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
        onClick={() => setOpen(true)}
        className="px-3 min-h-11 sm:min-h-0 sm:py-1 rounded-lg text-xs font-semibold whitespace-nowrap border border-emerald-300 bg-emerald-50 text-emerald-800 hover:bg-emerald-100"
      >
        📍 Điểm danh
      </button>
      <Modal
        open={open}
        onClose={() => setOpen(false)}
        title="📍 Điểm danh"
        subtitle="Bãi xe Trần Văn Kỳ · Bãi xe Dịch vụ · Quầy vé: trong Đại Nội"
      >
        <div className="space-y-3">
          <p className="text-xs text-slate-600">
            {state.kind
              ? `Lần gần nhất hôm nay: ${state.kind === 'vao' ? 'vào ca' : 'ra ca'} lúc ${formatDateTime(state.at)}`
              : 'Hôm nay bạn chưa điểm danh.'}
          </p>
          <p className="text-[11px] text-slate-500">
            Máy chủ tự tính khoảng cách từ vị trí của bạn; ở quá xa sẽ bị từ chối.
          </p>
          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              disabled={busy || state.kind === 'vao'}
              onClick={() => go('vao')}
              className="py-3 rounded-xl font-bold text-white bg-emerald-600 disabled:opacity-50"
            >
              {busy ? 'Đang xử lý…' : 'Vào ca'}
            </button>
            <button
              type="button"
              disabled={busy || state.kind !== 'vao'}
              onClick={() => go('ra')}
              className="py-3 rounded-xl font-bold text-white bg-slate-700 disabled:opacity-50"
            >
              {busy ? 'Đang xử lý…' : 'Ra ca'}
            </button>
          </div>
        </div>
      </Modal>
    </>
  )
}
