'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { cancelOrderAction } from '@/features/ticketing'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { useShowMore } from '@/shared/lib/use-show-more'
import { ShowMore } from '@/shared/ui/show-more'
import { useToast } from '@/shared/ui/toast'
import { completeTripAction, previewTripAction, startManualAction } from '../actions'
import {
  type ActiveOrder,
  type DispatchBoard,
  minutesSince,
  type RoadCash,
  returnEta,
  returningMinutes,
  type TripPreview,
  tripLeft,
  WAIT_ALERT_MIN,
  type WaitingOrder,
  type WaiveCandidate,
} from '../domain/dispatch'
import { CompleteTripDialog } from './complete-trip-dialog'
import { RoadCashPanel } from './road-cash-panel'
import { useAutoRefresh, useNow } from './use-board-live'
import { WaiveRequestPanel } from './waive-request-panel'

type Props = {
  board: DispatchBoard
  roadCash: RoadCash[]
  waiveCandidates: WaiveCandidate[]
  waiveLimit: number
  canAssign: boolean
  canComplete: boolean
  canReceiveCash: boolean
  canCancel?: boolean
  canSell?: boolean
}

const card = 'bg-white rounded-xl p-4 border border-slate-200 shadow-xs'

/** Điều xe: theo dõi khách chờ, xe đang chạy + XE VỀ, đội xe (03_GIAO_DIEN, tab "3. Điều xe"). */
export function DispatchScreen({
  board,
  roadCash,
  waiveCandidates,
  waiveLimit,
  canAssign,
  canComplete,
  canReceiveCash,
  canCancel = false,
  canSell = true,
}: Props) {
  const toast = useToast()
  const router = useRouter()
  const [pending, start] = useTransition()
  const nowMs = useNow(board.nowMs)
  useAutoRefresh()
  const [closing, setClosing] = useState<{ order: ActiveOrder; preview: TripPreview } | null>(null)
  const [busy, setBusy] = useState<Set<string>>(new Set())

  const active = [...board.active].sort(
    (a, b) => (tripLeft(a, nowMs)?.left ?? 999) - (tripLeft(b, nowMs)?.left ?? 999),
  )

  const waitingMore = useShowMore(board.waiting)
  const activeMore = useShowMore(active)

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
      const res = await safeAction(
        completeTripAction({
          code: o.code,
          ...(overtime === undefined ? {} : { overtime }),
          ...(reason ? { reason } : {}),
        }),
      )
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
      const res = await safeAction(previewTripAction(o.code))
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
                  Khách đang chờ xe (xếp theo giờ mua vé — chờ lâu nhất đón trước)
                </h3>
                <p className="text-xs text-slate-500">
                  Lái xe tự thống nhất thứ tự đón và quét QR trên vé để nhận chuyến. Quầy chỉ theo dõi, và cho
                  xe chạy khi lái xe không quét được vé.
                </p>
              </div>
              {canSell && (
                <Link
                  href="/ban-nhanh"
                  className="px-3 py-1.5 rounded-lg text-xs font-semibold bg-imperial-700 text-white hover:bg-imperial-800"
                >
                  + Bán vé
                </Link>
              )}
            </div>
            <div className="space-y-3">
              {board.waiting.length === 0 ? (
                <div className="p-6 text-center bg-emerald-50 border border-emerald-200 rounded-xl text-xs text-emerald-800 font-medium">
                  Không có khách nào đang chờ xe.
                </div>
              ) : (
                waitingMore.visible.map((w, idx) => (
                  <WaitingCard
                    key={w.code}
                    order={w}
                    index={idx}
                    readyDrivers={board.readyDrivers}
                    nowMs={nowMs}
                    canAssign={canAssign}
                    canCancel={canCancel}
                    onCancel={(why) =>
                      start(async () => {
                        const res = await safeAction(cancelOrderAction({ code: w.code, reason: why }))
                        toast(res.ok ? `Đã hủy vé ${w.code}.` : res.error, res.ok ? 'success' : 'warning')
                        if (res.ok) router.refresh()
                      })
                    }
                    pending={pending}
                    onAllowStart={(driver, why) =>
                      start(async () => {
                        const res = await safeAction(startManualAction({ code: w.code, driver, reason: why }))
                        toast(
                          res.ok ? `Đã cho xe chạy vé ${w.code}, bắt đầu tính giờ.` : res.error,
                          res.ok ? 'success' : 'warning',
                        )
                      })
                    }
                  />
                ))
              )}
              <ShowMore remaining={waitingMore.remaining} onMore={waitingMore.more} />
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
                activeMore.visible.map((o) => (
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
              <ShowMore remaining={activeMore.remaining} onMore={activeMore.more} />
            </div>
          </div>

          <WaiveRequestPanel items={waiveCandidates} limit={waiveLimit} />
          <RoadCashPanel items={roadCash} canReceive={canReceiveCash} />
        </div>

        <div className="space-y-4">
          <div className={card}>
            <h3 className="text-sm font-bold text-slate-900 mb-3">Đội xe sẵn sàng tại bến</h3>
            <div className="space-y-2.5">
              {[...board.fleet]
                // xe sắp về bãi lên đầu (trả khách lâu nhất = sắp tới bãi nhất), còn lại giữ thứ tự
                .map((c, i) => ({
                  c,
                  i,
                  back: c.status === 'Sẵn sàng' ? returningMinutes(c.location, nowMs) : null,
                }))
                .sort(
                  (a, b) =>
                    Number(b.back !== null) - Number(a.back !== null) ||
                    (b.back ?? 0) - (a.back ?? 0) ||
                    a.i - b.i,
                )
                .map(({ c, back }) => {
                  if (back !== null) {
                    const eta = returnEta(c.location, nowMs)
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
                          {eta && (
                            <div className="text-[12px] text-amber-900 font-extrabold">
                              Dự kiến về bãi lúc {eta.at}{' '}
                              {eta.left > 0 ? `(còn ${eta.left} phút)` : '(sắp tới)'}
                            </div>
                          )}
                        </div>
                        <span className="px-2 py-0.5 rounded-full text-[10px] font-bold bg-amber-400 text-slate-900">
                          🔙 Đang về bãi
                        </span>
                      </div>
                    )
                  }
                  const onBreak = c.status === 'Sẵn sàng' && c.driverState === 'tam_nghi'
                  const badge = onBreak
                    ? 'bg-slate-200 text-slate-700'
                    : c.status === 'Sẵn sàng'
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
                        {onBreak ? '☕ Tạm nghỉ' : c.status}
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
              1. Chờ lâu nhất đón trước; lái xe tự thống nhất với nhau.
              <br />
              2. Lái xe chỉ nhận chuyến sau khi vào ca và nhận xe (kiểm xe, nhập pin).
              <br />
              3. Mỗi xe một vé: đoàn trên 7 khách được bán thành nhiều vé, vé nào xe đó, tính giờ riêng.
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

function groupTag(seq: number | null, size: number | null) {
  return size && size > 1 ? `Xe ${seq}/${size} của đoàn` : ''
}

function WaitingCard({
  order: w,
  index,
  readyDrivers,
  nowMs,
  canAssign,
  canCancel,
  pending,
  onAllowStart,
  onCancel,
}: {
  order: WaitingOrder
  index: number
  readyDrivers: DispatchBoard['readyDrivers']
  nowMs: number
  canAssign: boolean
  pending: boolean
  onAllowStart: (driver: string, reason: string) => void
  canCancel: boolean
  onCancel: (reason: string) => void
}) {
  const [cancelling, setCancelling] = useState(false)
  const [cancelWhy, setCancelWhy] = useState('')
  const [allowing, setAllowing] = useState(false)
  const [driver, setDriver] = useState('')
  const [why, setWhy] = useState('')
  const waited = minutesSince(w.createdAt, nowMs)
  const late = waited >= WAIT_ALERT_MIN
  const tag = groupTag(w.groupSeq, w.groupSize)

  return (
    <div
      className={`p-4 rounded-xl border flex flex-col md:flex-row md:items-center justify-between gap-4 ${late ? 'border-rose-400 bg-rose-50' : 'border-amber-300 bg-amber-50/60'}`}
    >
      <div className="space-y-1.5">
        <div className="flex items-center gap-2 flex-wrap">
          <span className="grid place-items-center min-w-8 h-8 px-1.5 rounded-lg bg-amber-500 text-slate-950 font-extrabold text-sm">
            {index + 1}
          </span>
          <span
            className={`font-extrabold text-lg tracking-wide ${w.phone ? 'text-slate-900' : 'text-slate-400 text-sm font-semibold'}`}
          >
            📞 {w.phone || 'Chưa có SĐT'}
          </span>
          <span
            className={`px-2.5 py-1 rounded-lg font-extrabold text-sm ${late ? 'bg-rose-600 text-white' : waited >= 5 ? 'bg-amber-400 text-slate-950' : 'bg-emerald-600 text-white'}`}
          >
            ⏱ Chờ {waited} phút
          </span>
          <span className="px-2 py-0.5 rounded bg-imperial-100 text-imperial-800 font-bold text-xs">
            {w.vehicles} xe
          </span>
          {tag && (
            <span className="px-2 py-0.5 rounded bg-imperial-100 text-imperial-800 font-bold text-[11px]">
              {tag}
            </span>
          )}
        </div>
        <p className="text-xs text-slate-800 font-medium">
          {w.routeName} · <strong className="text-imperial-700">{w.guests} khách</strong>
        </p>
        <p className="text-xs text-slate-600">
          📍 <strong>{w.pickup || '—'}</strong> · mua vé lúc {formatTimeDate(w.createdAt).slice(0, 5)} ·{' '}
          {w.code} · {w.customer || 'Khách lẻ'} · {w.source || '—'}
        </p>
      </div>
      {(canAssign || canCancel) && (
        <div className="flex flex-col gap-2 shrink-0 md:max-w-md">
          {canAssign &&
            !cancelling &&
            (allowing ? (
              <div className="space-y-1.5">
                <select
                  value={driver}
                  aria-label="Lái xe nhận chuyến"
                  onChange={(e) => setDriver(e.target.value)}
                  className="w-full px-3 py-2 rounded-lg border border-slate-300 bg-white text-xs"
                >
                  <option value="">-- Chọn lái xe (đã vào ca, đã nhận xe) --</option>
                  {readyDrivers.map((d) => (
                    <option key={d.staffCode} value={d.staffCode}>
                      {d.name} · xe {d.car} · {d.trips} chuyến
                    </option>
                  ))}
                </select>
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
                    disabled={pending || !driver || why.trim().length < 3}
                    onClick={() => {
                      onAllowStart(driver, why.trim())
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
                Lái xe không quét được vé? Cho xe chạy
              </button>
            ))}
          {canCancel &&
            !allowing &&
            (cancelling ? (
              <div className="space-y-1.5">
                <input
                  value={cancelWhy}
                  maxLength={300}
                  onChange={(e) => setCancelWhy(e.target.value)}
                  aria-label="Lý do hủy đơn"
                  placeholder="Lý do hủy (VD: khách đổi ý, bán nhầm)"
                  className="w-full px-3 py-2 rounded-lg border border-slate-300 text-xs"
                />
                <div className="flex gap-2">
                  <button
                    type="button"
                    onClick={() => {
                      setCancelling(false)
                      setCancelWhy('')
                    }}
                    className="flex-1 px-3 py-2 rounded-lg text-xs font-bold border border-slate-300 bg-white"
                  >
                    Thôi
                  </button>
                  <button
                    type="button"
                    disabled={pending || cancelWhy.trim().length < 3}
                    onClick={() => {
                      onCancel(cancelWhy.trim())
                      setCancelling(false)
                      setCancelWhy('')
                    }}
                    className="flex-[2] px-3 py-2 rounded-lg text-xs font-bold bg-rose-600 text-white disabled:opacity-40"
                  >
                    Xác nhận hủy đơn
                  </button>
                </div>
              </div>
            ) : (
              <button
                type="button"
                onClick={() => setCancelling(true)}
                className="px-3 py-2 rounded-lg text-xs font-bold border border-rose-300 bg-white text-rose-700"
              >
                Hủy đơn
              </button>
            ))}
        </div>
      )}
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
          {groupTag(o.groupSeq, o.groupSize) && (
            <span className="px-2 py-0.5 rounded bg-imperial-100 text-imperial-800 font-bold text-[11px]">
              {groupTag(o.groupSeq, o.groupSize)}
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
