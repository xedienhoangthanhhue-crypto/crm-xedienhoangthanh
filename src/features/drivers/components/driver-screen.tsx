'use client'

import { useEffect, useState, useTransition } from 'react'
import { OPEN_CHECKIN_EVENT } from '@/features/hr'
import { createClient } from '@/lib/supabase/browser'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import {
  ackNoticeAction,
  attachPhotoAction,
  dropoffAction,
  setStateAction,
  startTripAction,
} from '../actions'
import {
  countdownText,
  type DriverEvent,
  type DriverHome,
  minutesLeft,
  type OvertimeDue,
  photoPath,
  type RoadRoute,
  STATE_LABEL,
  type WaitingTicket,
} from '../domain/driver'
import { CameraCapture } from './camera-capture'
import { CarForm } from './car-form'
import { CustomerPhone } from './customer-phone'
import { EventsPanel } from './events-panel'
import { FaultForm } from './fault-form'
import { OvertimeDuePanel } from './overtime-due'
import { PlacePicker } from './place-picker'
import { QrScanner } from './qr-scanner'
import { RoadForm } from './road-form'
import { useDriverLive, useNow, useWakeLock } from './use-driver-live'
import { WaitingList } from './waiting-list'

type Props = {
  home: DriverHome
  /** Đã điểm danh vào ca hôm nay (lần điểm danh gần nhất là "vào ca"). */
  checkedIn: boolean
  canSelf: boolean
  canConfirm: boolean
  canFixCar: boolean
  events: DriverEvent[]
  roster: { code: string; name: string }[]
  routes: RoadRoute[]
  overtime: OvertimeDue
  waitingTickets: WaitingTicket[]
}

const big = 'w-full py-5 rounded-2xl text-xl font-extrabold shadow-md disabled:opacity-60'

/** Màn Lái xe & Hàng lượt: nút TO, dùng một tay. Mọi bước đi qua Server Action → RPC (máy chủ giữ luật). */
export function DriverScreen({
  home,
  checkedIn,
  canSelf,
  canConfirm,
  canFixCar,
  events,
  roster,
  routes,
  overtime,
  waitingTickets,
}: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [camera, setCamera] = useState(false)
  const [scanning, setScanning] = useState(false)
  // iPhone/Zalo: camera trong trang bị ép thành trình phát video → dùng camera gốc của máy
  const [native, setNative] = useState(false)
  const [photoFile, setPhotoFile] = useState<File | null>(null)
  const [place, setPlace] = useState('')
  useEffect(() => setNative(/iPhone|iPad|iPod|Zalo/i.test(navigator.userAgent)), [])
  const [busyMsg, setBusyMsg] = useState('')
  const [confirmEnd, setConfirmEnd] = useState(false)
  const nowMs = useNow(home.serverNow)
  useDriverLive()

  const me = home.me
  const state = me?.state ?? null
  const ready = state === 'nghi' || state === 'cho'
  useWakeLock(canSelf && ready)

  /** Quét QR trên vé nào thì NHẬN chuyến đó: máy chủ ghi tên lái xe + số xe, bắt đầu tính giờ. */
  function startTrip(token: string) {
    setScanning(false)
    start(async () => {
      const res = await safeAction(startTripAction(token))
      toast(
        res.ok ? 'Đã nhận chuyến — bắt đầu tính giờ, chúc chạy an toàn!' : res.error,
        res.ok ? 'success' : 'error',
      )
    })
  }

  function setState(s: 'tam_nghi' | 'tan_ca' | 'nghi') {
    start(async () => {
      const res = await safeAction(setStateAction(s))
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
    setCamera(false)
    setPhotoFile(null)
    const orderCode = me.orderCode
    start(async () => {
      toast('📷 Đang gửi ảnh trả khách…', 'warning')
      const path = photoPath(orderCode, home.myCode, new Date())
      let upError = false
      try {
        const up = await createClient().storage.from('tra-khach').upload(path, blob, {
          contentType: 'image/jpeg',
          upsert: false,
        })
        upError = Boolean(up.error)
      } catch {
        upError = true
      }
      if (upError) {
        toast('Chưa gửi được ảnh. Kiểm tra mạng rồi bấm ĐÃ TRẢ KHÁCH chụp lại.', 'error')
        return
      }
      const attached = await safeAction(attachPhotoAction({ orderCode, path }))
      if (!attached.ok) {
        toast(`Đã lưu ảnh nhưng chưa gắn vào đơn: ${attached.error}`, 'error')
        return
      }
      const res = await safeAction(dropoffAction(place))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setPlace('')
      if (res.data.overtimeAmount > 0) {
        toast(
          `⏱️ Khách đi quá ${res.data.overtimeMin} phút — báo khách và thu thêm ${formatVnd(res.data.overtimeAmount)}`,
          'warning',
        )
      }
      const msg = res.data.busy
        ? '🔥 Khách đang đợi — về bãi quét QR trên vé để nhận chuyến tiếp'
        : 'Đã trả khách. Về bãi chờ khách mới'
      setBusyMsg(msg)
      toast(msg)
    })
  }

  const order = home.order
  const left = order ? minutesLeft(order, nowMs) : null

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
            onClick={() =>
              start(async () => {
                const res = await safeAction(ackNoticeAction())
                if (!res.ok) toast(res.error, 'warning')
              })
            }
            className="mt-2 block w-full py-2 rounded-xl bg-amber-500 text-white font-bold"
          >
            Đã đọc
          </button>
        </div>
      ) : null}
      {canSelf && <OvertimeDuePanel due={overtime} />}
      {canSelf && (
        <div className="rounded-2xl royal-gradient text-white p-4 flex items-center gap-3">
          <div className="flex-1 min-w-0">
            <div className="text-xs opacity-80">Trạng thái của bạn</div>
            <div className="text-lg font-extrabold">
              {!state
                ? 'Chưa vào ca'
                : !me?.carCode && state !== 'tan_ca'
                  ? 'Chưa nhận xe'
                  : STATE_LABEL[state]}
            </div>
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
          {checkedIn ? (
            <CarForm cars={home.cars} currentCar={me?.carCode ?? null} rejoin={state === 'tan_ca'} />
          ) : (
            <div className="rounded-2xl border-2 border-emerald-500 bg-emerald-50 p-4 space-y-3 text-center">
              <div className="text-lg font-extrabold text-emerald-900">Điểm danh xong mới chọn được xe</div>
              <button
                type="button"
                onClick={() => window.dispatchEvent(new Event(OPEN_CHECKIN_EVENT))}
                className={`${big} bg-emerald-600 text-white`}
              >
                📍 ĐIỂM DANH
              </button>
            </div>
          )}
        </>
      )}

      {canSelf && me?.carCode && (ready || state === 'tam_nghi') && (
        <div className="space-y-3">
          {busyMsg && (
            <div className="p-3 rounded-xl bg-amber-100 border border-amber-300 text-sm font-bold">
              {busyMsg}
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
          ) : (
            <>
              <button
                type="button"
                disabled={pending}
                onClick={() => setScanning(true)}
                className={`${big} bg-emerald-600 text-white`}
              >
                📷 QUÉT QR TRÊN VÉ — NHẬN CHUYẾN
              </button>
              <p className="text-center text-xs text-slate-500">
                Thống nhất thứ tự đón với anh em trong nhóm Zalo, rồi quét mã trên vé của khách mình đón.
              </p>
            </>
          )}
          <WaitingList tickets={waitingTickets} nowMs={nowMs} />
          <CustomerPhone label="📞 SĐT khách chuyến vừa xong (xem được 2 ngày)" />
          <div className="grid grid-cols-2 gap-3">
            {state === 'nghi' || state === 'cho' ? (
              <button
                type="button"
                disabled={pending}
                onClick={() => setState('tam_nghi')}
                className="py-4 rounded-2xl border-2 border-slate-300 bg-white font-bold disabled:opacity-60"
              >
                ☕ TẠM NGHỈ
              </button>
            ) : (
              <span />
            )}
            <button
              type="button"
              disabled={pending}
              onClick={() => setConfirmEnd(true)}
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
                    setCamera(true)
                  }
                }}
              />
            </label>
          ) : (
            <button
              type="button"
              disabled={pending || place.trim().length < 2}
              onClick={() => setCamera(true)}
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

      {scanning && ready && <QrScanner onToken={startTrip} onCancel={() => setScanning(false)} />}

      {camera && me?.orderCode && me.carCode && (
        <CameraCapture
          orderCode={me.orderCode}
          staffCode={home.myCode}
          carCode={me.carCode}
          kind="dropoff"
          file={native ? photoFile : undefined}
          onPickFile={setPhotoFile}
          onCancel={() => {
            setCamera(false)
            setPhotoFile(null)
          }}
          onSend={sendDropoff}
        />
      )}

      <Modal open={confirmEnd} onClose={() => setConfirmEnd(false)} title="Tan ca?">
        <div className="space-y-3 text-sm">
          <p>
            Tan ca là trả xe{me?.carCode ? ` ${me.carCode}` : ''} về bãi sạc và thôi nhận khách hôm nay. Muốn
            chạy tiếp phải nhận xe lại.
          </p>
          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              onClick={() => setConfirmEnd(false)}
              className="py-4 rounded-2xl border-2 border-slate-300 bg-white font-bold"
            >
              Chưa, làm tiếp
            </button>
            <button
              type="button"
              disabled={pending}
              onClick={() => {
                setConfirmEnd(false)
                setState('tan_ca')
              }}
              className="py-4 rounded-2xl bg-rose-600 text-white font-bold disabled:opacity-60"
            >
              🏁 Tan ca
            </button>
          </div>
        </div>
      </Modal>

      <EventsPanel events={events} canConfirm={canConfirm} canFixCar={canFixCar} />
    </div>
  )
}
