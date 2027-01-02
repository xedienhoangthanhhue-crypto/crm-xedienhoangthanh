'use client'

import { useEffect, useState, useTransition } from 'react'
import { CheckinInline } from '@/features/hr'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { type OvertimeRate, overtimeFee } from '@/shared/lib/overtime-rate'
import { useToast } from '@/shared/ui/toast'
import {
  ackNoticeAction,
  arrivedAction,
  type DropoffResult,
  setStateAction,
  startTripAction,
} from '../actions'
import {
  type CarChoice,
  type DriverEvent,
  type DriverHome,
  lateMinutes,
  type OvertimeDue,
  type RoadRoute,
  STATE_LABEL,
  secondsLeft,
  type WaitingTicket,
} from '../domain/driver'
import type { GroupPanel as GroupPanelData } from '../domain/group-panel'
import { CameraCapture } from './camera-capture'
import { CarForm } from './car-form'
import { CustomerPhone } from './customer-phone'
import { DropoffStatus } from './dropoff-status'
import { EventsPanel } from './events-panel'
import { CoverForm, FaultForm } from './fault-form'
import { GroupPanel } from './group-panel'
import { OvertimeDuePanel } from './overtime-due'
import { PlacePicker } from './place-picker'
import { QrScanner } from './qr-scanner'
import { RoadForm } from './road-form'
import { TripCountdown } from './trip-countdown'
import { useDriverLive, useNow, useWakeLock } from './use-driver-live'
import { useDropoff } from './use-dropoff'
import { WaitingList } from './waiting-list'

type Props = {
  home: DriverHome
  /** Đủ xe đang dùng, kể cả xe người khác giữ (0141) */
  cars: CarChoice[]
  /** Đã điểm danh vào ca hôm nay (lần điểm danh gần nhất là "vào ca"). */
  checkedIn: boolean
  /** Lần điểm danh gần nhất hôm nay, dùng cho khối VÀO CA. */
  lastCheckin: { kind: 'vao' | 'ra' | null; at: string | null }
  /** Tài khoản thử được bỏ qua định vị. */
  skipLocation: boolean
  /** Họ tên và ngày Việt Nam (máy chủ tính) để chào trên khối VÀO CA. */
  greet: { fullName: string; gender: 'nam' | 'nu' | null; today: string }
  canSelf: boolean
  canConfirm: boolean
  canFixCar: boolean
  events: DriverEvent[]
  roster: { code: string; name: string }[]
  routes: RoadRoute[]
  overtime: OvertimeDue
  /** Bảng giá bù giờ của máy chủ, để hiện tiền tạm tính lúc đang chạy quá giờ. */
  rates: OvertimeRate[]
  waitingTickets: WaitingTicket[]
  groupPanel: GroupPanelData
  /** Xe của tôi đang mang nhãn "Đang về bãi" (đã trả khách, chưa báo tới bãi). */
  carReturning: boolean
}

const big = 'w-full py-5 rounded-2xl text-xl font-extrabold shadow-md disabled:opacity-60'

/** Màn Lái xe & Hàng lượt: nút TO, dùng một tay. Mọi bước đi qua Server Action → RPC (máy chủ giữ luật). */
export function DriverScreen({
  home,
  cars,
  checkedIn,
  lastCheckin,
  skipLocation,
  greet,
  canSelf,
  canConfirm,
  canFixCar,
  events,
  roster,
  routes,
  overtime,
  rates,
  waitingTickets,
  groupPanel,
  carReturning,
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
  const nowMs = useNow(home.serverNow)
  useDriverLive()

  const me = home.me
  const state = me?.state ?? null
  const ready = state === 'nghi' || state === 'cho'
  const dropoff = useDropoff(home.myCode)
  useWakeLock((canSelf && ready) || dropoff.sending)

  /** Quét QR trên vé nào thì NHẬN chuyến đó: máy chủ ghi tên lái xe + số xe, bắt đầu tính giờ. */
  function startTrip(token: string, viaGallery = false) {
    setScanning(false)
    start(async () => {
      const res = await safeAction(startTripAction(token, viaGallery))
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

  function arrived() {
    start(async () => {
      const res = await safeAction(arrivedAction())
      toast(
        res.ok ? 'Đã báo xe về bãi. Chúc anh chị đón khách thuận lợi!' : res.error,
        res.ok ? 'success' : 'error',
      )
    })
  }

  // Không bọc trong start(): trạng thái "đang gửi" phải hiện ngay, transition sẽ giữ lại tới khi gửi xong
  async function sendDropoff(blob: Blob) {
    if (!me?.orderCode || !me.carCode) return
    const orderCode = me.orderCode
    setCamera(false)
    setPhotoFile(null)
    showDropoff(await dropoff.sendNew(orderCode, place, blob))
  }

  function showDropoff(done: DropoffResult | null) {
    if (!done) return
    setPlace('')
    if (done.overtimeAmount > 0) {
      toast(
        `⏱️ Khách đi trễ ${done.overtimeMin} phút, bù giờ ${formatVnd(done.overtimeAmount)}. Báo khách ra quầy vé`,
        'warning',
      )
    }
    const msg = done.busy
      ? '🔥 Khách đang đợi — về bãi quét QR trên vé để nhận chuyến tiếp'
      : 'Đã trả khách. Về bãi chờ khách mới'
    setBusyMsg(msg)
    toast(msg)
  }

  const order = home.order
  const left = order ? secondsLeft(order, nowMs) : null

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
      {canSelf && <GroupPanel panel={groupPanel} />}
      {canSelf && <OvertimeDuePanel due={overtime} rates={rates} />}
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
            <>
              <CarForm
                key={me?.carCode ?? ''}
                cars={cars}
                currentCar={me?.carCode ?? null}
                rejoin={state === 'tan_ca'}
              />
              {state !== 'tan_ca' && <CoverForm roster={roster} />}
            </>
          ) : (
            <CheckinInline
              last={lastCheckin}
              skipLocation={skipLocation}
              fullName={greet.fullName}
              gender={greet.gender}
              today={greet.today}
            />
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
          {carReturning && state !== 'tam_nghi' && (
            <div>
              <button
                type="button"
                disabled={pending}
                onClick={arrived}
                className={`${big} bg-amber-400 text-slate-900`}
              >
                🅿️ ĐÃ VỀ BÃI THÁI HÒA
              </button>
              <p className="mt-1 text-center text-sm font-semibold text-slate-600">
                Xe về tới bãi, GPS tự ghi. Tới nơi 2 phút mà nút còn đây thì bấm giúp.
              </p>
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
          </div>
          <p className="text-center text-xs text-slate-500">
            Hết ca: bấm 📍 Điểm danh trên đầu trang rồi chọn Ra ca. Xe sẽ tự về bãi sạc.
          </p>
          <RoadForm routes={routes} />
          <FaultForm />
          <CoverForm roster={roster} />
          <details className="rounded-xl border border-slate-200 bg-white p-1">
            <summary className="cursor-pointer p-2 text-sm font-semibold text-slate-700">🔁 Đổi xe</summary>
            <CarForm key={me.carCode} cars={cars} currentCar={me.carCode} rejoin={false} />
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
              <TripCountdown
                seconds={left}
                className="text-4xl"
                fee={overtimeFee(lateMinutes(left), rates, order.vehicles, order.durationMin)}
              />
            )}
          </div>
          <CustomerPhone />
          <DropoffStatus
            sending={dropoff.sending}
            unsent={dropoff.unsent?.shot.orderCode === order.code ? dropoff.unsent : null}
            onResend={async (shot) => showDropoff(await dropoff.send(shot))}
          />
          <PlacePicker places={home.places} value={place} onChange={setPlace} />
          {native ? (
            <label
              className={`${big} bg-blue-600 text-white text-center block ${place.trim().length < 2 ? 'opacity-50' : ''}`}
            >
              📷 CHỤP ẢNH ĐỂ TRẢ KHÁCH
              <input
                type="file"
                accept="image/*"
                capture="environment"
                disabled={pending || dropoff.sending || place.trim().length < 2}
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
              disabled={pending || dropoff.sending || place.trim().length < 2}
              onClick={() => setCamera(true)}
              className={`${big} bg-blue-600 text-white`}
            >
              📷 CHỤP ẢNH ĐỂ TRẢ KHÁCH
            </button>
          )}
          <p className="text-center text-xs text-slate-500">
            Chọn điểm trả và chụp ảnh khách xuống xe mới báo xong chuyến được.
          </p>
          {me?.carCode && !dropoff.sending && (
            <details className="rounded-xl border border-slate-200 bg-white p-1">
              <summary className="cursor-pointer p-3 text-sm font-semibold text-slate-700">
                🔁 Đổi xe giữa chuyến (xe hỏng, hết pin…)
              </summary>
              <CarForm key={me.carCode} cars={cars} currentCar={me.carCode} rejoin={false} running />
            </details>
          )}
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

      <EventsPanel events={events} canConfirm={canConfirm} canFixCar={canFixCar} />
    </div>
  )
}
