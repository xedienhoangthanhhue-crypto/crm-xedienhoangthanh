'use client'

import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { checkinAction, checkinDistanceAction, type DistanceResult } from '../actions'
import { type Gender, lateMessage } from '../domain/friendly'

export type Last = { kind: 'vao' | 'ra' | null; at: string | null }

/** Điểm danh dùng chung cho nút trên header và khối "VÀO CA" ở màn Lái xe: đo khoảng cách, gửi điểm danh. */
export type Who = { fullName: string; gender: Gender }

export function useCheckin(last: Last, skipLocation: boolean, who?: Who) {
  const toast = useToast()
  const router = useRouter()
  const [pending, start] = useTransition()
  const [state, setState] = useState<Last>(last)
  const [locating, setLocating] = useState(false)
  const [dist, setDist] = useState<DistanceResult | null>(null)
  const [distMsg, setDistMsg] = useState('')
  const [measuring, setMeasuring] = useState(false)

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

  function submit(
    kind: 'vao' | 'ra',
    lat: number,
    lng: number,
    accuracy: number | null,
    onDone?: () => void,
  ) {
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
      if (kind === 'vao' && res.data.lateMin > 0 && who) {
        toast(lateMessage(who.gender, who.fullName, res.data.lateMin), 'warning')
      }
      onDone?.()
      router.refresh()
    })
  }

  function go(kind: 'vao' | 'ra', onDone?: () => void) {
    // Tài khoản thử: máy chủ bỏ qua định vị, không cần hỏi GPS
    if (skipLocation) {
      submit(kind, 0, 0, null, onDone)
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
          onDone,
        )
      },
      () => {
        setLocating(false)
        toast('Không lấy được vị trí. Hãy cho phép định vị cho trang này rồi thử lại', 'error')
      },
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    )
  }

  return { state, dist, distMsg, measuring, locating, pending, busy: pending || locating, measure, go }
}
