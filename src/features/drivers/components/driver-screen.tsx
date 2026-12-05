'use client'

import { useEffect, useState, useTransition } from 'react'
import { createClient } from '@/lib/supabase/browser'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useToast } from '@/shared/ui/toast'
import {
  ackNoticeAction,
  attachPhotoAction,
  attachPickupPhotoAction,
  checkinAction,
  dropoffAction,
  passAction,
  pickupAction,
  setStateAction,
} from '../actions'
import {
  countdownText,
  type DriverEvent,
  type DriverHome,
  minutesLeft,
  photoPath,
  pickupPhotoPath,
  queueOf,
  type RoadRoute,
  STATE_LABEL,
} from '../domain/driver'
import { CameraCapture } from './camera-capture'
import { CarForm } from './car-form'
import { CustomerPhone } from './customer-phone'
import { EventsPanel } from './events-panel'
import { FaultForm } from './fault-form'
import { PlacePicker } from './place-picker'
import { QueueView } from './queue-view'
import { RoadForm } from './road-form'
import { SupervisorBoard } from './supervisor-board'
import { TurnAlert } from './turn-alert'
import { useDriverLive, useNow, useTurnAlert, useWakeLock } from './use-driver-live'

type Props = {
  home: DriverHome
  canSelf: boolean
  canReorder: boolean
  canPassOther: boolean
  canConfirm: boolean
  canFixCar: boolean
  locationCheck: boolean
  events: DriverEvent[]
  roster: { code: string; name: string }[]
  routes: RoadRoute[]
}

const big = 'w-full py-5 rounded-2xl text-xl font-extrabold shadow-md disabled:opacity-60'

/** Màn Lái xe & Hàng lượt: nút TO, dùng một tay. Mọi bước đi qua Server Action → RPC (máy chủ giữ luật). */
export function DriverScreen({
  home,
  canSelf,
  canReorder,
  canPassOther,
  canConfirm,
  canFixCar,
  locationCheck,
  events,
  roster,
  routes,
}: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [camera, setCamera] = useState<'pickup' | 'dropoff' | null>(null)
  // iPhone/Zalo: camera trong trang bị ép thành trình phát video → dùng camera gốc của máy
  const [native, setNative] = useState(false)
  const [photoFile, setPhotoFile] = useState<File | null>(null)
  const [place, setPlace] = useState('')
  useEffect(() => setNative(/iPhone|iPad|iPod|Zalo/i.test(navigator.userAgent)), [])
  const [busyMsg, setBusyMsg] = useState('')
  const nowMs = useNow(home.serverNow)
  useDriverLive()

  const me = home.me
  const state = me?.state ?? null
  useWakeLock(canSelf && (state === 'cho' || state === 'toi_luot'))
  const unlockSound = useTurnAlert(canSelf && state === 'toi_luot')

  function checkin() {
    unlockSound()
    if (!locationCheck) {
      start(async () => {
        const res = await checkinAction({})
        toast(res.ok ? 'Đã báo sẵn sàng — quầy vé sẽ gọi bạn' : res.error, res.ok ? 'success' : 'warning')
      })
      return
    }
    if (!navigator.geolocation) {
      toast('Điện thoại không có định vị — không báo sẵn sàng được', 'error')
      return
    }
    toast('Đang kiểm tra vị trí…', 'warning')
    navigator.geolocation.getCurrentPosition(
      (p) =>
        start(async () => {
          const res = await checkinAction({
            lat: p.coords.latitude,
            lng: p.coords.longitude,
            accuracy: p.coords.accuracy,
          })
          toast(res.ok ? 'Đã báo sẵn sàng — quầy vé sẽ gọi bạn' : res.error, res.ok ? 'success' : 'warning')
        }),
      () => toast('Không lấy được vị trí — bật GPS và cho phép trình duyệt dùng vị trí', 'error'),
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    )
  }

  /** Ảnh vé vào kho riêng tư → gắn vào đơn (máy chủ ghi giờ) → báo ĐÃ ĐÓN KHÁCH. */
  function sendPickup(blob: Blob) {
    if (!me?.orderCode || !me.carCode) return
    setCamera(null)
    setPhotoFile(null)
    const orderCode = me.orderCode
    start(async () => {
      toast('📷 Đang gửi ảnh vé…', 'warning')
      const path = pickupPhotoPath(orderCode, home.myCode, new Date())
      const up = await createClient().storage.from('tra-khach').upload(path, blob, {
        contentType: 'image/jpeg',
        upsert: false,
      })
      if (up.error) {
        toast('Chưa gửi được ảnh vé. Kiểm tra mạng rồi bấm CHỤP VÉ lại.', 'error')
        return
      }
      const attached = await attachPickupPhotoAction({ orderCode, path })
      if (!attached.ok) {
        toast(`Đã lưu ảnh nhưng chưa gắn vào đơn: ${attached.error}`, 'error')
        return
      }
      const res = await pickupAction()
      toast(res.ok ? 'Bắt đầu chuyến — chúc chạy an toàn!' : res.error, res.ok ? 'success' : 'error')
    })
  }

  /** Không chụp được vé: báo đã đón kèm lý do (máy chủ lưu lý do + nhật ký). */
  function skipPickup(reason: string) {
    start(async () => {
      const res = await pickupAction(reason)
      toast(
        res.ok ? 'Bắt đầu chuyến — lý do không chụp vé đã được ghi lại' : res.error,
        res.ok ? 'success' : 'error',
      )
    })
  }

  function pass() {
    start(async () => {
      const res = await passAction()
      toast(res.ok ? 'Đã trả đơn về quầy, bạn vẫn đang sẵn sàng' : res.error, res.ok ? 'success' : 'error')
    })
  }

  function setState(s: 'tam_nghi' | 'tan_ca' | 'nghi') {
    start(async () => {
      const res = await setStateAction(s)
      if (!res.ok) {
        toast(res.error, 'warning')
        return
      }
      if (res.data.carLost) toast('Xe của bạn đã có người khác nhận — nhận xe lại để vào ca', 'warning')
    })
  }

  /** Ảnh vào kho riêng tư (ngoại lệ duy nhất cho phép client ghi Storage) → gắn vào đơn → báo trả khách. */
  function sendDropoff(blob: Blob) {
    if (!me?.orderCode || !me.carCode) return
    setCamera(null)
    setPhotoFile(null)
    const orderCode = me.orderCode
    start(async () => {
      toast('📷 Đang gửi ảnh trả khách…', 'warning')
      const path = photoPath(orderCode, home.myCode, new Date())
      const up = await createClient().storage.from('tra-khach').upload(path, blob, {
        contentType: 'image/jpeg',
        upsert: false,
      })
      if (up.error) {
        toast('Chưa gửi được ảnh. Kiểm tra mạng rồi bấm ĐÃ TRẢ KHÁCH chụp lại.', 'error')
        return
      }
      const attached = await attachPhotoAction({ orderCode, path })
      if (!attached.ok) {
        toast(`Đã lưu ảnh nhưng chưa gắn vào đơn: ${attached.error}`, 'error')
        return
      }
      const res = await dropoffAction(place)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setPlace('')
      if (res.data.overtimeAmount > 0) {
        toast(
          `⏱️ Khách đi quá ${res.data.overtimeMin} phút — báo quầy thu thêm ${formatVnd(res.data.overtimeAmount)}`,
          'warning',
        )
      }
      const msg = res.data.busy
        ? '🔥 Khách đang đợi — về bãi báo sẵn sàng, quầy vé sẽ gọi'
        : 'Đã trả khách. Về bãi rồi bấm BÁO SẴN SÀNG'
      setBusyMsg(msg)
      toast(msg)
    })
  }

  const order = home.order
  const left = order ? minutesLeft(order, nowMs) : null
  const waitingQueue = queueOf(home.rows).length

  return (
    <div className="max-w-xl mx-auto space-y-3 pb-24">
      {me?.notice ? (
        <div
          role="alert"
          className="rounded-2xl bg-amber-100 border-2 border-amber-400 p-4 text-sm font-semibold text-amber-900"
        >
          ⚠ {me.notice}
          <button
            type="button"
            disabled={pending}
            onClick={() => start(async () => void (await ackNoticeAction()))}
            className="mt-2 block w-full py-2 rounded-xl bg-amber-500 text-white font-bold"
          >
            Đã đọc
          </button>
        </div>
      ) : null}
      {canSelf && (
        <div className="rounded-2xl royal-gradient text-white p-4 flex items-center gap-3">
          <div className="flex-1 min-w-0">
            <div className="text-xs opacity-80">Trạng thái của bạn</div>
            <div className="text-lg font-extrabold">{state ? STATE_LABEL[state] : 'Chưa vào ca'}</div>
          </div>
          <div className="text-right text-sm">
            <div>{me?.carCode ? `Xe ${me.carCode}` : 'Chưa nhận xe'}</div>
            <div className="opacity-80">{me?.trips ?? 0} chuyến hôm nay</div>
          </div>
        </div>
      )}

      {canSelf && (!me?.carCode || state === 'tan_ca') && (
        <>
          {state === 'tan_ca' && (
            <button
              type="button"
              disabled={pending}
              onClick={() => setState('nghi')}
              className={`${big} bg-slate-700 text-white`}
            >
              ↩️ QUAY LẠI CA
            </button>
          )}
          <CarForm cars={home.cars} currentCar={me?.carCode ?? null} rejoin={state === 'tan_ca'} />
        </>
      )}

      {canSelf && me?.carCode && (state === 'nghi' || state === 'tam_nghi') && (
        <div className="space-y-3">
          {busyMsg && (
            <div className="p-3 rounded-xl bg-amber-100 border border-amber-300 text-sm font-bold">
              {busyMsg}
            </div>
          )}
          {home.waiting > 0 && waitingQueue === 0 && (
            <div className="p-3 rounded-xl bg-rose-50 border border-rose-300 text-sm font-bold text-rose-800">
              🔥 Đang có {home.waiting} đơn chờ xe — báo sẵn sàng để quầy vé gọi nhận khách
            </div>
          )}
          {state === 'tam_nghi' ? (
            <button
              type="button"
              disabled={pending}
              onClick={() => setState('nghi')}
              className={`${big} bg-slate-700 text-white`}
            >
              ↩️ QUAY LẠI LÀM
            </button>
          ) : null}
          <button
            type="button"
            disabled={pending}
            onClick={checkin}
            className={`${big} bg-emerald-600 text-white`}
          >
            📍 BÁO SẴN SÀNG
          </button>
          <div className="grid grid-cols-2 gap-3">
            {state === 'nghi' && (
              <button
                type="button"
                disabled={pending}
                onClick={() => setState('tam_nghi')}
                className="py-4 rounded-2xl border-2 border-slate-300 bg-white font-bold disabled:opacity-60"
              >
                ☕ TẠM NGHỈ
              </button>
            )}
            <button
              type="button"
              disabled={pending}
              onClick={() => setState('tan_ca')}
              className="py-4 rounded-2xl border-2 border-rose-300 bg-white text-rose-700 font-bold disabled:opacity-60"
            >
              🏁 TAN CA
            </button>
          </div>
          <RoadForm routes={routes} />
          <FaultForm roster={roster} />
          <details className="rounded-xl border border-slate-200 bg-white p-1">
            <summary className="cursor-pointer p-2 text-sm font-semibold text-slate-700">🔁 Đổi xe</summary>
            <CarForm cars={home.cars} currentCar={me.carCode} rejoin={false} />
          </details>
        </div>
      )}

      {canSelf && state === 'cho' && (
        <>
          <QueueView rows={home.rows} myCode={home.myCode} waiting={home.waiting} />
          <CustomerPhone label="📞 SĐT khách chuyến vừa xong (xem được 2 ngày)" />
          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              disabled={pending}
              onClick={() => setState('tam_nghi')}
              className="py-4 rounded-2xl border-2 border-slate-300 bg-white font-bold disabled:opacity-60"
            >
              ☕ TẠM NGHỈ
            </button>
            <button
              type="button"
              disabled={pending}
              onClick={() => setState('nghi')}
              className="py-4 rounded-2xl border-2 border-slate-300 bg-white font-bold disabled:opacity-60"
            >
              ↩️ RỜI HÀNG
            </button>
          </div>
        </>
      )}

      {canSelf && state === 'dang_chay' && order && (
        <div className="space-y-3">
          <div className="rounded-2xl bg-blue-50 border border-blue-300 p-4 space-y-1">
            <div className="text-sm font-bold text-blue-800">🚗 Đang chạy</div>
            <div className="text-xl font-extrabold text-slate-900">{order.routeName}</div>
            <div className="text-sm text-slate-700">
              👥 {order.guests} khách · Mã đơn {order.code}
            </div>
            {left !== null && (
              <div className={`text-3xl font-extrabold ${left < 0 ? 'text-rose-700' : 'text-blue-700'}`}>
                ⏱️ {countdownText(left)}
              </div>
            )}
          </div>
          <CustomerPhone />
          <PlacePicker places={home.places} value={place} onChange={setPlace} />
          {native ? (
            <label
              className={`${big} bg-blue-600 text-white text-center block ${place.trim().length < 2 ? 'opacity-50' : ''}`}
            >
              📷 ĐÃ TRẢ KHÁCH
              <input
                type="file"
                accept="image/*"
                capture="environment"
                disabled={pending || place.trim().length < 2}
                className="sr-only"
                onChange={(e) => {
                  const f = e.target.files?.[0]
                  e.target.value = ''
                  if (f) {
                    setPhotoFile(f)
                    setCamera('dropoff')
                  }
                }}
              />
            </label>
          ) : (
            <button
              type="button"
              disabled={pending || place.trim().length < 2}
              onClick={() => setCamera('dropoff')}
              className={`${big} bg-blue-600 text-white`}
            >
              📷 ĐÃ TRẢ KHÁCH
            </button>
          )}
          <p className="text-center text-xs text-slate-500">
            Chọn điểm trả và chụp ảnh khách xuống xe mới báo xong chuyến được.
          </p>
        </div>
      )}

      {canSelf && state === 'toi_luot' && (
        <TurnAlert
          order={order}
          pending={pending}
          native={native}
          onOpenCamera={() => setCamera('pickup')}
          onPickFile={(f) => {
            setPhotoFile(f)
            setCamera('pickup')
          }}
          onPass={pass}
          onSkip={skipPickup}
        />
      )}

      {camera && me?.orderCode && me.carCode && (
        <CameraCapture
          orderCode={me.orderCode}
          staffCode={home.myCode}
          carCode={me.carCode}
          kind={camera}
          file={native ? photoFile : undefined}
          onPickFile={setPhotoFile}
          onCancel={() => {
            setCamera(null)
            setPhotoFile(null)
          }}
          onSend={camera === 'pickup' ? sendPickup : sendDropoff}
        />
      )}

      <EventsPanel events={events} canConfirm={canConfirm} canFixCar={canFixCar} />

      {(canReorder || canPassOther) && (
        <SupervisorBoard
          rows={home.rows}
          nowMs={nowMs}
          canReorder={canReorder}
          canPassOther={canPassOther}
          myCode={home.myCode}
        />
      )}
    </div>
  )
}
