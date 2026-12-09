'use client'

import Link from 'next/link'
import { useState, useTransition } from 'react'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { useToast } from '@/shared/ui/toast'
import {
  allowStartAction,
  assignCarsAction,
  assignDriversAction,
  completeTripAction,
  previewTripAction,
  unassignDriversAction,
} from '../actions'
import {
  type ActiveOrder,
  type DispatchBoard,
  hhmmVn,
  minutesSince,
  queueEtas,
  type RoadCash,
  returningMinutes,
  type TripPreview,
  tripLeft,
  WAIT_ALERT_MIN,
  type WaitingOrder,
} from '../domain/dispatch'
import { CompleteTripDialog } from './complete-trip-dialog'
import { RoadCashPanel } from './road-cash-panel'
import { useAutoRefresh, useNow } from './use-board-live'

type Props = {
  board: DispatchBoard
  roadCash: RoadCash[]
  canAssign: boolean
  canComplete: boolean
  canReceiveCash: boolean
}

const card = 'bg-white rounded-xl p-4 border border-slate-200 shadow-xs'

/** Điều xe: hàng chờ + giao xe tay, xe đang chạy + XE VỀ, đội xe (03_GIAO_DIEN, tab "3. Điều xe"). */
export function DispatchScreen({ board, roadCash, canAssign, canComplete, canReceiveCash }: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const nowMs = useNow(board.nowMs)
  useAutoRefresh()
  const [closing, setClosing] = useState<{ order: ActiveOrder; preview: TripPreview } | null>(null)
  const [busy, setBusy] = useState<Set<string>>(new Set())

  const etas = queueEtas(board.waiting, board.ready.length, board.active, nowMs)
  const active = [...board.active].sort(
    (a, b) => (tripLeft(a, nowMs)?.left ?? 999) - (tripLeft(b, nowMs)?.left ?? 999),
  )

  function lock(code: string, on: boolean) {
    setBusy((cur) => {
      const next = new Set(cur)
      if (on) next.add(code)
      else next.delete(code)
      return next
    })
  }

  function openPrint(code: string) {
    // Phiếu bù giờ chỉ in SAU khi máy chủ lưu xong, đúng số máy chủ đã chốt (AGENTS 20)
    const w = window.open(
      `/in/ve/${encodeURIComponent(code)}?mode=bugio&print=1`,
      '_blank',
      'width=420,height=700',
    )
    if (!w) toast('Trình duyệt chặn cửa sổ in — cho phép pop-up để in phiếu bù giờ', 'warning')
  }

  function finish(o: ActiveOrder, overtime: number | undefined, reason: string) {
    if (busy.has(o.code)) return // chống bấm XE VỀ 2 lần
    lock(o.code, true)
    start(async () => {
      const res = await completeTripAction({
        code: o.code,
        ...(overtime === undefined ? {} : { overtime }),
        ...(reason ? { reason } : {}),
      })
      lock(o.code, false)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setClosing(null)
      toast(`Chuyến ${o.code} đã hoàn tất! Xe ${o.cars} đã sẵn sàng đón khách tiếp theo.`)
      if (res.data.pendingApproval)
        toast(
          `Đề nghị miễn ${res.data.waiveAmount.toLocaleString('vi-VN')}đ cần điều hành / giám đốc duyệt. Trong lúc chờ, vẫn thu đủ ${res.data.overtimeAmount.toLocaleString('vi-VN')}đ.`,
          'warning',
        )
      if (res.data.overtimeAmount > 0) openPrint(o.code)
    })
  }

  /** Bấm XE VỀ: máy chủ cho số liệu bù giờ; không quá giờ thì hoàn tất luôn, quá giờ thì hỏi tiền. */
  function startComplete(o: ActiveOrder) {
    if (busy.has(o.code)) return
    lock(o.code, true)
    start(async () => {
      const res = await previewTripAction(o.code)
      lock(o.code, false)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      if (res.data.status !== 'Đang chạy') {
        toast(`Đơn ${o.code} không còn ở trạng thái Đang chạy`, 'warning')
        return
      }
      if (res.data.maxAmount <= 0) {
        // không quá giờ, hoặc quá trong ngưỡng miễn tự động → hoàn tất luôn, không cần quyết định
        finish(o, undefined, '')
        return
      }
      setClosing({ order: o, preview: res.data })
    })
  }

  return (
    <div className="space-y-6">
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        <div className="lg:col-span-2 space-y-4">
          <div className={card}>
            <div className="flex flex-wrap items-center justify-between gap-2 mb-4">
              <div>
                <h3 className="text-sm font-bold text-slate-900 flex items-center gap-2">
                  <span className="w-2.5 h-2.5 rounded-full bg-amber-500" />
                  Hàng chờ khách đang đợi phân xe (Ưu tiên theo thứ tự giờ vào hàng)
                </h3>
                <p className="text-xs text-slate-500">
                  Chọn xe điện đang sẵn sàng để điều phối ngay tại Điện Thái Hòa, BX Nguyễn Hoàng hoặc Cửa
                  Hiển Nhơn
                </p>
              </div>
              <Link
                href="/ban-nhanh"
                className="px-3 py-1.5 rounded-lg text-xs font-semibold bg-imperial-700 text-white hover:bg-imperial-800"
              >
                + Thêm đoàn vào hàng chờ
              </Link>
            </div>
            <div className="space-y-3">
              {board.waiting.length === 0 ? (
                <div className="p-6 text-center bg-emerald-50 border border-emerald-200 rounded-xl text-xs text-emerald-800 font-medium">
                  Hiện không có đoàn khách nào phải chờ. Tất cả các đơn đã được phân xe!
                </div>
              ) : (
                board.waiting.map((w, idx) => (
                  <WaitingCard
                    key={w.code}
                    order={w}
                    index={idx}
                    ready={board.ready}
                    readyDrivers={board.readyDrivers}
                    eta={etas[w.code] ?? null}
                    nowMs={nowMs}
                    canAssign={canAssign}
                    pending={pending}
                    onAssignDrivers={(staff) =>
                      start(async () => {
                        const res = await assignDriversAction({ code: w.code, staff })
                        toast(
                          res.ok
                            ? `Đã giao ${res.data.drivers} (xe ${res.data.cars}) đón đoàn ${w.customer || w.code}. Lái xe nhận thông báo TỚI LƯỢT.`
                            : res.error,
                          res.ok ? 'success' : 'warning',
                        )
                      })
                    }
                    onUnassign={(reason) =>
                      start(async () => {
                        const res = await unassignDriversAction({ code: w.code, reason })
                        toast(
                          res.ok ? `Đã gỡ lái xe khỏi ${w.code}` : res.error,
                          res.ok ? 'success' : 'warning',
                        )
                      })
                    }
                    onAllowStart={(why) =>
                      start(async () => {
                        const res = await allowStartAction({ code: w.code, reason: why })
                        toast(
                          res.ok
                            ? `Đã cho xe chạy ${w.code}. Lái xe bấm vào dòng "Không quét được".`
                            : res.error,
                          res.ok ? 'success' : 'warning',
                        )
                      })
                    }
                    onAssign={(cars, why) =>
                      start(async () => {
                        const res = await assignCarsAction({ code: w.code, cars, reason: why })
                        toast(
                          res.ok
                            ? `Đã điều xe ${res.data.cars} đón đoàn ${w.customer || w.code}!`
                            : res.error,
                          res.ok ? 'success' : 'warning',
                        )
                      })
                    }
                  />
                ))
              )}
            </div>
          </div>

          <div className={card}>
            <div className="mb-4">
              <h3 className="text-sm font-bold text-slate-900 flex items-center gap-2">
                <span className="w-2.5 h-2.5 rounded-full bg-blue-500 animate-ping" />
                Các chuyến xe đang phục vụ trong Đại Nội Huế
              </h3>
              <p className="text-xs text-slate-500">
                Bấm "Hoàn tất chuyến" khi xe trả khách để giải phóng xe về trạng thái Sẵn sàng
              </p>
            </div>
            <div className="space-y-3">
              {active.length === 0 ? (
                <div className="p-5 text-center bg-slate-50 border border-slate-200 rounded-xl text-xs text-slate-500">
                  Chưa có chuyến xe nào đang chạy trên tuyến.
                </div>
              ) : (
                active.map((o) => (
                  <ActiveCard
                    key={o.code}
                    order={o}
                    nowMs={nowMs}
                    canComplete={canComplete}
                    pending={pending || busy.has(o.code)}
                    onComplete={() => startComplete(o)}
                  />
                ))
              )}
            </div>
          </div>

          <RoadCashPanel items={roadCash} canReceive={canReceiveCash} />
        </div>

        <div className="space-y-4">
          <div className={card}>
            <h3 className="text-sm font-bold text-slate-900 mb-3">Đội xe sẵn sàng tại bến</h3>
            <div className="space-y-2.5">
              {board.fleet.map((c) => {
                const back = c.status === 'Sẵn sàng' ? returningMinutes(c.location, nowMs) : null
                if (back !== null) {
                  return (
                    <div
                      key={c.code}
                      className="p-2.5 rounded-lg border border-amber-300 bg-amber-50 flex items-center justify-between text-xs"
                    >
                      <div>
                        <div className="font-bold text-slate-900">
                          {c.code} <span className="font-normal text-slate-500">· {c.driver}</span>
                        </div>
                        <div className="text-[11px] text-amber-800 font-semibold">
                          Đã trả khách {back ? `${back} phút trước` : 'vừa xong'} · Pin {c.battery ?? '—'}%
                        </div>
                      </div>
                      <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-amber-400 text-slate-900">
                        🔙 Đang về bãi
                      </span>
                    </div>
                  )
                }
                const badge =
                  c.status === 'Sẵn sàng'
                    ? 'bg-emerald-100 text-emerald-800'
                    : c.status === 'Đang chạy'
                      ? 'bg-blue-100 text-blue-800'
                      : c.status === 'Đang sạc'
                        ? 'bg-amber-100 text-amber-800'
                        : 'bg-rose-100 text-rose-800'
                return (
                  <div
                    key={c.code}
                    className="p-2.5 rounded-lg border border-slate-200 flex items-center justify-between text-xs"
                  >
                    <div>
                      <div className="font-bold text-slate-900">
                        {c.code} <span className="font-normal text-slate-500">· {c.driver}</span>
                      </div>
                      <div className="text-[11px] text-slate-500">
                        {c.location} · Pin {c.battery ?? '—'}%
                      </div>
                    </div>
                    <span className={`px-2 py-0.5 rounded-full text-[10px] font-semibold ${badge}`}>
                      {c.status}
                    </span>
                  </div>
                )
              })}
            </div>
          </div>

          <div className="bg-imperial-900 text-white rounded-xl p-4 space-y-2">
            <div className="text-xs font-bold text-royalGold-400 uppercase tracking-wider">
              Quy tắc Điều phối công bằng
            </div>
            <p className="text-xs text-purple-100 leading-relaxed">
              1. Ưu tiên đoàn vào hàng chờ trước hoặc có người cao tuổi / trẻ nhỏ.
              <br />
              2. Chỉ phân xe có mức pin ≥ 25% và trạng thái "Sẵn sàng".
              <br />
              3. Đoàn &gt; 7 khách tự động tách thành 2 xe chạy nối tiếp.
            </p>
          </div>
        </div>
      </div>

      <CompleteTripDialog
        order={closing?.order ?? null}
        preview={closing?.preview ?? null}
        pending={pending}
        onClose={() => setClosing(null)}
        onConfirm={(overtime, reason) => closing && finish(closing.order, overtime, reason)}
      />
    </div>
  )
}

function WaitingCard({
  order: w,
  index,
  ready,
  readyDrivers,
  eta,
  nowMs,
  canAssign,
  pending,
  onAssign,
  onAssignDrivers,
  onUnassign,
  onAllowStart,
}: {
  order: WaitingOrder
  index: number
  ready: DispatchBoard['ready']
  readyDrivers: DispatchBoard['readyDrivers']
  eta: ReturnType<typeof queueEtas>[string]
  nowMs: number
  canAssign: boolean
  pending: boolean
  onAssign: (cars: string[], reason: string) => void
  onAssignDrivers: (staff: string[]) => void
  onUnassign: (reason: string) => void
  onAllowStart: (reason: string) => void
}) {
  const need = Math.max(1, w.vehicles)
  const [carMode, setCarMode] = useState(false)
  const [picked, setPicked] = useState<Record<number, string>>({})
  const [pickedDriver, setPickedDriver] = useState<Record<number, string>>({})
  const [unassigning, setUnassigning] = useState(false)
  const [reason, setReason] = useState('')
  const [allowing, setAllowing] = useState(false)
  const [why, setWhy] = useState('')
  const waited = minutesSince(w.createdAt, nowMs)
  const late = waited >= WAIT_ALERT_MIN
  const etaMin = eta ? Math.max(0, Math.round((eta.at - nowMs) / 60000)) : null
  const enough = ready.length >= need
  const chosen = Array.from({ length: need }, (_, i) => picked[i] ?? ready[i]?.code ?? '')
  const ok = enough && chosen.every(Boolean) && new Set(chosen).size === chosen.length
  const driversEnough = readyDrivers.length >= need
  const chosenDrivers = Array.from(
    { length: need },
    (_, i) => pickedDriver[i] ?? readyDrivers[i]?.staffCode ?? '',
  )
  const driversOk =
    driversEnough && chosenDrivers.every(Boolean) && new Set(chosenDrivers).size === chosenDrivers.length

  return (
    <div
      className={`p-4 rounded-xl border flex flex-col md:flex-row md:items-center justify-between gap-4 ${late ? 'border-rose-400 bg-rose-50' : 'border-amber-300 bg-amber-50/60'}`}
    >
      <div className="space-y-1">
        <div className="flex items-center gap-2 flex-wrap">
          <span className="px-2 py-0.5 rounded bg-amber-500 text-slate-950 font-bold text-[11px]">
            #{index + 1}
          </span>
          <span className="font-bold text-sm text-imperial-800">
            {w.code} — {w.customer}
          </span>
          <span
            className={`px-2.5 py-1 rounded-lg font-extrabold text-sm ${late ? 'bg-rose-600 text-white' : waited >= 5 ? 'bg-amber-400 text-slate-950' : 'bg-emerald-600 text-white'}`}
          >
            ⏱ Đã chờ {waited} phút
          </span>
          <span className="text-[11px] text-slate-500">
            vào hàng lúc {formatTimeDate(w.createdAt).slice(0, 5)}
          </span>
        </div>
        <p className="text-xs text-slate-800 font-medium">
          {w.routeName} ·{' '}
          <strong className="text-imperial-700">
            {w.guests} khách (Cần {w.vehicles} xe)
          </strong>
        </p>
        <p className="text-xs text-slate-600">
          📍 Điểm đón: <strong>{w.pickup || '—'}</strong> · Nguồn: {w.source || '—'}
        </p>
      </div>
      <div className="flex flex-col gap-2 shrink-0 md:max-w-md">
        {w.inQueue ? (
          <>
            <p className="text-xs font-semibold text-blue-800 bg-blue-50 border border-blue-200 rounded-lg px-2.5 py-1.5">
              🚦 Đã giao {w.drivers || 'lái xe'}
              {w.cars ? ` (xe ${w.cars})` : ''} — chờ ra đón khách
            </p>
            {canAssign &&
              (allowing ? (
                <div className="space-y-1.5">
                  <input
                    value={why}
                    maxLength={150}
                    onChange={(e) => setWhy(e.target.value)}
                    aria-label="Lý do không quét được vé"
                    placeholder="Lý do (VD: vé rách, camera lái xe hỏng)"
                    className="w-full px-3 py-2 rounded-lg border border-slate-300 text-xs"
                  />
                  <div className="flex gap-2">
                    <button
                      type="button"
                      onClick={() => setAllowing(false)}
                      className="flex-1 px-3 py-2 rounded-lg text-xs font-bold border border-slate-300 bg-white"
                    >
                      Thôi
                    </button>
                    <button
                      type="button"
                      disabled={pending || why.trim().length < 3}
                      onClick={() => {
                        onAllowStart(why.trim())
                        setAllowing(false)
                        setWhy('')
                      }}
                      className="flex-[2] px-3 py-2 rounded-lg text-xs font-bold bg-amber-600 text-white disabled:opacity-40"
                    >
                      Cho xe chạy
                    </button>
                  </div>
                </div>
              ) : (
                <button
                  type="button"
                  onClick={() => setAllowing(true)}
                  className="px-3 py-2 rounded-lg text-xs font-bold border border-amber-400 bg-white text-amber-800"
                >
                  Không quét được vé? Cho xe chạy
                </button>
              ))}
            {canAssign &&
              (unassigning ? (
                <div className="space-y-1.5">
                  <input
                    value={reason}
                    maxLength={300}
                    onChange={(e) => setReason(e.target.value)}
                    aria-label="Lý do gỡ lái xe"
                    placeholder="Lý do gỡ (VD: lái xe báo bận, không thấy ra)"
                    className="w-full px-3 py-2 rounded-lg border border-slate-300 text-xs"
                  />
                  <div className="flex gap-2">
                    <button
                      type="button"
                      onClick={() => setUnassigning(false)}
                      className="flex-1 px-3 py-2 rounded-lg text-xs font-bold border border-slate-300 bg-white"
                    >
                      Giữ nguyên
                    </button>
                    <button
                      type="button"
                      disabled={pending || reason.trim().length < 3}
                      onClick={() => {
                        onUnassign(reason.trim())
                        setUnassigning(false)
                        setReason('')
                      }}
                      className="flex-[2] px-3 py-2 rounded-lg text-xs font-bold bg-rose-600 text-white disabled:opacity-40"
                    >
                      Gỡ lái xe, chọn người khác
                    </button>
                  </div>
                </div>
              ) : (
                <button
                  type="button"
                  onClick={() => setUnassigning(true)}
                  className="px-3 py-2 rounded-lg text-xs font-bold border border-rose-300 bg-white text-rose-700"
                >
                  Gỡ lái xe để chọn người khác
                </button>
              ))}
          </>
        ) : carMode ? (
          <>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
              {chosen.map((val, i) => (
                <select
                  // biome-ignore lint/suspicious/noArrayIndexKey: ô chọn xe theo thứ tự cố định 1..n
                  key={i}
                  aria-label={`Xe thứ ${i + 1}/${need}`}
                  value={val}
                  disabled={!canAssign || ready.length === 0}
                  onChange={(e) => setPicked((p) => ({ ...p, [i]: e.target.value }))}
                  className="px-3 py-2 rounded-lg border border-slate-300 bg-white text-xs"
                >
                  {ready.length === 0 ? (
                    <option value="">-- Hết xe sẵn sàng --</option>
                  ) : (
                    ready.map((c) => (
                      <option key={c.code} value={c.code}>
                        {c.code} ({c.driver || '—'} · {c.trips} chuyến · Pin {c.battery ?? '—'}%)
                      </option>
                    ))
                  )}
                </select>
              ))}
            </div>
            {!enough && (
              <p className="text-[11px] text-rose-600 font-semibold">
                Chỉ còn {ready.length}/{need} xe sẵn sàng, chờ thêm xe về bến.
              </p>
            )}
            <input
              value={why}
              maxLength={150}
              onChange={(e) => setWhy(e.target.value)}
              aria-label="Lý do không giao qua app lái xe"
              placeholder="Lý do (bắt buộc, vì không quét vé)"
              className="w-full px-3 py-2 rounded-lg border border-slate-300 text-xs"
            />
            {canAssign && (
              <button
                type="button"
                disabled={!ok || pending || why.trim().length < 3}
                onClick={() => onAssign(chosen, why.trim())}
                className="px-3.5 py-2 rounded-lg text-xs font-bold bg-imperial-700 text-white hover:bg-imperial-800 whitespace-nowrap disabled:opacity-40 disabled:cursor-not-allowed"
              >
                Điều {need} xe khởi hành cùng lúc (không qua app lái xe)
              </button>
            )}
            <button
              type="button"
              onClick={() => setCarMode(false)}
              className="text-[11px] underline text-slate-600"
            >
              ← Chọn theo lái xe đã báo sẵn sàng
            </button>
          </>
        ) : (
          <>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
              {chosenDrivers.map((val, i) => (
                <select
                  // biome-ignore lint/suspicious/noArrayIndexKey: ô chọn lái xe theo thứ tự cố định 1..n
                  key={i}
                  aria-label={`Lái xe thứ ${i + 1}/${need}`}
                  value={val}
                  disabled={!canAssign || readyDrivers.length === 0}
                  onChange={(e) => setPickedDriver((p) => ({ ...p, [i]: e.target.value }))}
                  className="px-3 py-2 rounded-lg border border-slate-300 bg-white text-xs"
                >
                  {readyDrivers.length === 0 ? (
                    <option value="">-- Chưa có lái xe báo sẵn sàng --</option>
                  ) : (
                    readyDrivers.map((d) => (
                      <option key={d.staffCode} value={d.staffCode}>
                        {d.name} · xe {d.car} · {d.trips} chuyến · sẵn sàng từ {hhmmVn(Date.parse(d.since))}
                      </option>
                    ))
                  )}
                </select>
              ))}
            </div>
            {!driversEnough && (
              <p className="text-[11px] text-rose-600 font-semibold">
                Chỉ có {readyDrivers.length}/{need} lái xe báo sẵn sàng. Nhắc lái xe bấm "Sẵn sàng" trên app.
              </p>
            )}
            {!driversEnough &&
              eta &&
              (etaMin !== null ? (
                <p className="text-xs font-bold text-blue-800 bg-blue-50 border border-blue-200 rounded-lg px-2.5 py-1.5">
                  🚗 Dự kiến có xe về lúc <span className="text-base">{hhmmVn(eta.at)}</span> (
                  {etaMin <= 0 ? 'sắp về' : `khoảng ${etaMin} phút nữa`})
                </p>
              ) : null)}
            {canAssign && (
              <button
                type="button"
                disabled={!driversOk || pending}
                onClick={() => onAssignDrivers(chosenDrivers)}
                className="px-3.5 py-2 rounded-lg text-xs font-bold bg-imperial-700 text-white hover:bg-imperial-800 whitespace-nowrap disabled:opacity-40 disabled:cursor-not-allowed"
              >
                Giao {need} lái xe ra đón khách
              </button>
            )}
            {canAssign && (
              <button
                type="button"
                onClick={() => setCarMode(true)}
                className="text-[11px] underline text-slate-600"
              >
                Giao xe không qua app lái xe →
              </button>
            )}
          </>
        )}
      </div>
    </div>
  )
}

function ActiveCard({
  order: o,
  nowMs,
  canComplete,
  pending,
  onComplete,
}: {
  order: ActiveOrder
  nowMs: number
  canComplete: boolean
  pending: boolean
  onComplete: () => void
}) {
  const t = tripLeft(o, nowMs)
  const left = t?.left ?? null
  const tone =
    left === null
      ? 'border-blue-200 bg-blue-50/50'
      : left < 0
        ? 'border-rose-400 bg-rose-50'
        : left <= 5
          ? 'border-amber-400 bg-amber-50'
          : 'border-blue-200 bg-blue-50/50'
  return (
    <div className={`p-4 rounded-xl border flex flex-wrap items-center justify-between gap-3 ${tone}`}>
      <div className="space-y-1">
        <div className="flex items-center gap-2 flex-wrap">
          <span className="px-2 py-0.5 rounded bg-blue-600 text-white font-bold text-xs">Xe {o.cars}</span>
          <span className="font-bold text-sm text-slate-900">🧑‍✈️ {o.drivers || '—'}</span>
          {left === null ? null : left < 0 ? (
            <span className="px-2 py-0.5 rounded bg-rose-600 text-white font-bold text-[11px]">
              ⚠ Quá giờ {-left} phút
            </span>
          ) : left <= 5 ? (
            <span className="px-2 py-0.5 rounded bg-amber-500 text-slate-950 font-bold text-[11px]">
              🔔 Sắp về bãi: còn {left} phút
            </span>
          ) : (
            <span className="px-2 py-0.5 rounded bg-white border border-blue-200 text-blue-700 font-semibold text-[11px]">
              Còn {t?.exact ? '' : '~'}
              {left} phút
            </span>
          )}
          {o.hasPhoto && (
            <span className="px-2 py-0.5 rounded bg-emerald-100 text-emerald-800 font-bold text-[11px]">
              📷 Đã có ảnh
            </span>
          )}
        </div>
        <p className="text-xs text-slate-800">
          <b className="text-imperial-700">{o.routeName.replace(/\s*\(.*\)\s*$/, '')}</b> · {o.guests} khách ·{' '}
          {o.code}
          {o.customer ? ` · ${o.customer}` : ''}
        </p>
      </div>
      {canComplete && (
        <button
          type="button"
          disabled={pending}
          onClick={onComplete}
          className="px-3.5 py-2 rounded-lg text-xs font-bold bg-emerald-600 text-white hover:bg-emerald-700 disabled:opacity-60"
        >
          ✓ Hoàn tất chuyến & Trả xe
        </button>
      )}
    </div>
  )
}
