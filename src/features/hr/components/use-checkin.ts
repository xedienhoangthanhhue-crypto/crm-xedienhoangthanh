'use client'

import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { checkinAction, checkinDistanceAction, type DistanceResult } from '../actions'
import { type Gender, lateMessage } from '../domain/friendly'
import { GEO_DENIED, geoErrorMessage, isInAppBrowser } from '../domain/geo'

/** Ra ca ngoài phạm vi / không có vị trí: chờ người dùng nhập lý do rồi mới gửi (0119). */
export type PendingExit = { lat: number | null; lng: number | null; accuracy: number | null; message: string }

export type Last = { kind: 'vao' | 'ra' | null; at: string | null }

/** Điểm danh dùng chung cho nút trên header và khối "VÀO CA" ở màn Lái xe: đo khoảng cách, gửi điểm danh. */
export type Who = { fullName: string; gender: Gender }

/** Lấy vị trí: thử GPS chính xác 10 giây; nếu chậm/không có tín hiệu thì thử lại bằng định vị thường (nhanh hơn). Bị chặn thì báo ngay. */
function locate(onOk: (pos: GeolocationPosition) => void, onFail: (message: string) => void) {
  const inApp = isInAppBrowser(navigator.userAgent)
  const attempt = (precise: boolean) =>
    navigator.geolocation.getCurrentPosition(
      onOk,
      (err) => {
        if (precise && err.code !== GEO_DENIED && !inApp) {
          attempt(false)
          return
        }
        onFail(geoErrorMessage(err.code, inApp))
      },
      precise
        ? { enableHighAccuracy: true, timeout: 10000, maximumAge: 0 }
        : { enableHighAccuracy: false, timeout: 20000, maximumAge: 60000 },
    )
  attempt(true)
}

export function useCheckin(last: Last, skipLocation: boolean, who?: Who) {
  const toast = useToast()
  const router = useRouter()
  const [pending, start] = useTransition()
  const [state, setState] = useState<Last>(last)
  const [locating, setLocating] = useState(false)
  const [dist, setDist] = useState<DistanceResult | null>(null)
  const [distMsg, setDistMsg] = useState('')
  const [measuring, setMeasuring] = useState(false)
  const [exit, setExit] = useState<PendingExit | null>(null)

  /** Đo khoảng cách tới bãi điểm danh gần nhất (máy chủ tính). Chưa ghi điểm danh. */
  function measure() {
    if (skipLocation) return
    if (!navigator.geolocation) {
      setDistMsg('Trình duyệt không hỗ trợ định vị')
      return
    }
    setMeasuring(true)
    setDistMsg('')
    locate(
      async (pos) => {
        const res = await safeAction(
          checkinDistanceAction({ lat: pos.coords.latitude, lng: pos.coords.longitude }),
        )
        setMeasuring(false)
        if (res.ok) setDist(res.data)
        else setDistMsg(res.error)
      },
      (message) => {
        setMeasuring(false)
        setDistMsg(message)
      },
    )
  }

  function submit(
    kind: 'vao' | 'ra',
    lat: number | null,
    lng: number | null,
    accuracy: number | null,
    onDone?: () => void,
    reason?: string,
  ) {
    start(async () => {
      const res = await safeAction(checkinAction({ kind, lat, lng, accuracy, reason }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setState({ kind: res.data.kind, at: res.data.at })
      const late = res.data.lateMin > 0 ? ` · trễ ${res.data.lateMin} phút` : ''
      // Ra ca ngoài phạm vi / không có vị trí: máy chủ ghi chú "Ra ca ..." (0119) → nhắc đây chỉ là ngoại lệ
      const exception = kind === 'ra' && res.data.place.startsWith('Ra ca ')
      if (exception) {
        setExit(null)
        toast(`Đã ra ca. ${res.data.place}`, 'warning')
        toast(
          'Đây chỉ là NGOẠI LỆ cho một vài lần. Từ lần sau phải ra ca đúng bãi điểm danh, ra ngoài nhiều lần sẽ bị quản lý nhắc.',
          'warning',
        )
      } else {
        toast(
          `${kind === 'vao' ? 'Đã vào ca' : 'Đã ra ca'} tại ${res.data.place}${late}`,
          res.data.lateMin > 0 ? 'warning' : 'success',
        )
      }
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
    // Ra ca ở đâu cũng được nhưng ngoài phạm vi / không có vị trí thì phải nhập lý do (0119)
    if (!navigator.geolocation) {
      if (kind === 'ra') {
        setExit({ lat: null, lng: null, accuracy: null, message: 'Không lấy được vị trí của bạn.' })
        return
      }
      toast('Trình duyệt không hỗ trợ định vị', 'error')
      return
    }
    setLocating(true)
    locate(
      async (pos) => {
        const accuracy = Number.isFinite(pos.coords.accuracy) ? Math.round(pos.coords.accuracy) : null
        if (kind === 'ra') {
          const d = await safeAction(
            checkinDistanceAction({ lat: pos.coords.latitude, lng: pos.coords.longitude }),
          )
          setLocating(false)
          if (d.ok && !d.data.ok) {
            setExit({
              lat: pos.coords.latitude,
              lng: pos.coords.longitude,
              accuracy,
              message: `Bạn đang cách ${d.data.place} khoảng ${d.data.distanceM.toLocaleString('vi-VN')} m, ngoài phạm vi ${d.data.radiusM} m.`,
            })
            return
          }
        } else setLocating(false)
        submit(kind, pos.coords.latitude, pos.coords.longitude, accuracy, onDone)
      },
      (message) => {
        setLocating(false)
        if (kind === 'ra') {
          setExit({ lat: null, lng: null, accuracy: null, message })
          return
        }
        toast(message, 'error')
      },
    )
  }

  /** Gửi ra ca kèm lý do (sau khi hệ thống báo ngoài phạm vi / không có vị trí). */
  function confirmExit(reason: string, onDone?: () => void) {
    if (!exit) return
    if (reason.trim().length < 3) {
      toast('Nhập lý do ra ca (ít nhất 3 chữ)', 'warning')
      return
    }
    submit('ra', exit.lat, exit.lng, exit.accuracy, onDone, reason.trim())
  }

  return {
    state,
    dist,
    distMsg,
    measuring,
    locating,
    pending,
    busy: pending || locating,
    measure,
    go,
    exit,
    cancelExit: () => setExit(null),
    confirmExit,
  }
}
