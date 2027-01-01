'use client'

import { useRouter } from 'next/navigation'
import { type ReactNode, useEffect, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { tripClock } from '@/shared/lib/trip-clock'
import { useShowMore } from '@/shared/lib/use-show-more'
import { Modal } from '@/shared/ui/modal'
import { ShowMore } from '@/shared/ui/show-more'
import { useToast } from '@/shared/ui/toast'
import {
  cancelOrderAction,
  changeOrderAction,
  orderPhotosAction,
  roadCashReceivedAction,
  searchOrdersAction,
} from '../actions'
import {
  canCancelStatus,
  canChangeStatus,
  FILTERS,
  type OrderFilter,
  type OrderItem,
  previewChange,
  type RouteChoice,
  STATUS_TONE,
} from '../domain/ticketing'

import { OvertimeLine } from './overtime-line'

type Props = {
  orders: OrderItem[]
  filter: OrderFilter
  day: string
  source: string
  ctv: string
  sources: { value: string; label: string }[]
  ctvs: { code: string; name: string }[]
  canCancel: boolean
  canChange: boolean
  /** Quyền đánh dấu đã thu (finance.mark_paid): nhận tiền mặt khách dọc đường từ lái xe. */
  canReceiveCash: boolean
  routes: RouteChoice[]
  canSell: boolean
  /** Biểu mẫu bán vé (dùng chung với Bán nhanh) hiện trong hộp "Tạo khách hàng & xuất vé". */
  sellForm: ReactNode
}

/** Khung "đang chạy": gói nào, đã chạy mấy phút (tự cập nhật mỗi 30 giây). Chỉ để xem — bù giờ do máy chủ tính. */
function RunningClock({
  routeName,
  durationMin,
  startedAt,
}: {
  routeName: string
  durationMin: number | null
  startedAt: string
}) {
  const [now, setNow] = useState(() => Date.now())
  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 30_000)
    return () => clearInterval(t)
  }, [])
  const { ran, left } = tripClock(startedAt, durationMin, now)
  const over = left === null ? 0 : -left
  return (
    <div
      className={`mt-1 rounded-lg border p-2 font-semibold ${
        over > 0
          ? 'border-rose-300 bg-rose-50 text-rose-900'
          : 'border-emerald-300 bg-emerald-50 text-emerald-900'
      }`}
    >
      ⏱ Đang chạy gói <b>{routeName.replace(/\s*\(.*\)\s*$/, '')}</b> · đã chạy <b>{ran} phút</b>
      {durationMin ? (
        over > 0 ? (
          <b> · quá {over} phút</b>
        ) : (
          <span>
            {' '}
            / {durationMin} phút · còn {left} phút
          </span>
        )
      ) : null}
    </div>
  )
}

const field = 'px-3 py-2 rounded-lg border border-slate-300 text-sm bg-white'

/** Danh sách đơn Bán vé (M07): lọc, tra 3 số cuối SĐT / tên / mã đơn, in vé, xem ảnh trả khách, hủy có lý do. */
export function OrdersPanel({
  orders,
  filter,
  day,
  source,
  ctv,
  sources,
  ctvs,
  canCancel,
  canChange,
  canReceiveCash,
  routes,
  canSell,
  sellForm,
}: Props) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [q, setQ] = useState('')
  const [found, setFound] = useState<OrderItem[] | null>(null)
  const [selling, setSelling] = useState(false)
  const [photos, setPhotos] = useState<{ code: string; pickup: string[]; dropoff: string[] } | null>(null)
  const [cancelling, setCancelling] = useState<OrderItem | null>(null)
  const [reason, setReason] = useState('')
  const [changing, setChanging] = useState<OrderItem | null>(null)
  const [newRoute, setNewRoute] = useState('')
  const [newGuests, setNewGuests] = useState('')
  const [changeReason, setChangeReason] = useState('')
  const [changePay, setChangePay] = useState<'Tiền mặt' | 'Chuyển khoản QR' | ''>('')

  // đổi bộ lọc / làm mới dữ liệu máy chủ → bỏ kết quả tra cũ
  // biome-ignore lint/correctness/useExhaustiveDependencies: chỉ cần chạy khi danh sách từ máy chủ đổi
  useEffect(() => setFound(null), [orders])

  const rows = found ?? orders
  const rowsMore = useShowMore(rows)

  function go(next: Partial<{ filter: string; day: string; source: string; ctv: string }>) {
    const p = new URLSearchParams()
    const v = { filter, day, source, ctv, ...next }
    if (v.filter && v.filter !== 'dang_xu_ly') p.set('filter', v.filter)
    if (v.day) p.set('day', v.day)
    if (v.source) p.set('source', v.source)
    if (v.ctv) p.set('ctv', v.ctv)
    const s = p.toString()
    router.push(s ? `/ban-ve?${s}` : '/ban-ve')
  }

  function search() {
    const text = q.trim()
    if (!text) {
      setFound(null)
      return
    }
    start(async () => {
      const res = await safeAction(searchOrdersAction({ filter: 'tat_ca', q: text }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setFound(res.data)
      if (res.data.length === 0) toast('Không thấy đơn nào khớp', 'warning')
    })
  }

  function viewPhotos(o: OrderItem) {
    start(async () => {
      const res = await safeAction(orderPhotosAction(o.code))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setPhotos({ code: o.code, ...res.data })
    })
  }

  function openChange(o: OrderItem) {
    setChanging(o)
    setNewRoute(routes.find((r) => r.name === o.routeName)?.code ?? '')
    setNewGuests(String(o.guests))
    setChangeReason('')
    setChangePay('')
  }

  const chosenRoute = routes.find((r) => r.code === newRoute)
  const guestsNum = Number.parseInt(newGuests, 10)
  const preview =
    changing && chosenRoute && guestsNum >= 1 && guestsNum <= 99
      ? previewChange(chosenRoute.price, guestsNum)
      : null
  const delta = preview && changing ? preview.amount - changing.amount : 0
  const sameAsNow = Boolean(
    changing && chosenRoute && chosenRoute.name === changing.routeName && guestsNum === changing.guests,
  )

  function doChange() {
    if (!changing || !chosenRoute || !preview) return
    const o = changing
    start(async () => {
      const res = await safeAction(
        changeOrderAction({
          code: o.code,
          routeCode: chosenRoute.name === o.routeName ? undefined : chosenRoute.code,
          guests: guestsNum === o.guests ? undefined : guestsNum,
          reason: changeReason.trim(),
          payment: changePay || undefined,
        }),
      )
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setChanging(null)
      const d = res.data.delta
      toast(
        d > 0
          ? `Đã đổi ${o.code}. Thu thêm ${formatVnd(d)} (${changePay}). Đơn mới ${formatVnd(res.data.newAmount)}.`
          : d < 0
            ? `Đã đổi ${o.code}. Hoàn lại cho khách ${formatVnd(-d)} và báo kế toán. Đơn mới ${formatVnd(res.data.newAmount)}.`
            : `Đã đổi ${o.code}. Tiền không đổi (${formatVnd(res.data.newAmount)}).`,
        d < 0 ? 'warning' : 'success',
      )
      router.refresh()
    })
  }

  /** Nhận tiền mặt khách dọc đường từ lái xe: máy chủ đánh dấu đã thu (không quay lại chưa thu được). */
  function receiveCash(code: string) {
    start(async () => {
      const res = await safeAction(roadCashReceivedAction(code))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(`Đã nhận tiền đơn ${code}`)
      setFound((list) => list?.map((x) => (x.code === code ? { ...x, paid: true } : x)) ?? null)
      router.refresh()
    })
  }

  function doCancel() {
    if (!cancelling) return
    const o = cancelling
    start(async () => {
      const res = await safeAction(cancelOrderAction({ code: o.code, reason: reason.trim() }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setCancelling(null)
      setReason('')
      toast(
        res.data.paid
          ? `Đã hủy ${o.code}. Đơn đã thu ${formatVnd(res.data.amount)} — hoàn 100% cho khách và báo kế toán.`
          : `Đã hủy ${o.code}.`,
        res.data.paid ? 'warning' : 'success',
      )
      router.refresh()
    })
  }

  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs space-y-3">
      <div className="flex flex-wrap items-center gap-2">
        <h3 className="text-sm font-bold text-slate-900 mr-auto">🎫 Danh sách đơn</h3>
        {canSell && (
          <button
            type="button"
            onClick={() => setSelling(true)}
            className="px-3 py-2 rounded-lg font-bold text-sm gold-gradient text-imperial-900"
          >
            ➕ Tạo khách hàng &amp; xuất vé
          </button>
        )}
      </div>

      <form
        className="flex gap-2"
        onSubmit={(e) => {
          e.preventDefault()
          search()
        }}
      >
        <input
          aria-label="Tra cứu"
          value={q}
          onChange={(e) => setQ(e.target.value)}
          placeholder="Tra 3 số cuối hoặc cả số điện thoại, tên khách, mã đơn"
          className={`${field} flex-1`}
        />
        <button
          type="submit"
          disabled={pending}
          className="px-4 py-2 rounded-lg bg-imperial-700 text-white text-sm font-bold disabled:opacity-50"
        >
          Tra
        </button>
        {found && (
          <button
            type="button"
            onClick={() => {
              setFound(null)
              setQ('')
            }}
            className="px-3 py-2 rounded-lg border border-slate-300 text-xs font-semibold"
          >
            Bỏ tra
          </button>
        )}
      </form>
      <div className="flex flex-wrap gap-1.5">
        {FILTERS.map((f) => (
          <button
            key={f.value}
            type="button"
            onClick={() => go({ filter: f.value })}
            className={`px-3 py-1.5 rounded-full text-xs font-bold border ${filter === f.value ? 'bg-imperial-700 text-white border-imperial-700' : 'bg-white text-slate-700 border-slate-300'}`}
          >
            {f.label}
          </button>
        ))}
      </div>
      <details className="group" open={Boolean(day || source || ctv)}>
        <summary className="cursor-pointer select-none text-xs font-bold text-slate-600 py-1">
          Lọc thêm (ngày, nguồn, CTV)
        </summary>
        <div className="grid grid-cols-2 md:grid-cols-4 gap-2 mt-2">
          <input
            type="date"
            aria-label="Ngày"
            value={day}
            onChange={(e) => go({ day: e.target.value })}
            className={field}
          />
          <select
            aria-label="Nguồn"
            value={source}
            onChange={(e) => go({ source: e.target.value })}
            className={field}
          >
            <option value="">Mọi nguồn</option>
            {sources.map((s) => (
              <option key={s.value} value={s.value}>
                {s.label}
              </option>
            ))}
          </select>
          <select
            aria-label="CTV"
            value={ctv}
            onChange={(e) => go({ ctv: e.target.value })}
            className={field}
          >
            <option value="">Mọi CTV</option>
            {ctvs.map((c) => (
              <option key={c.code} value={c.code}>
                {c.code} · {c.name}
              </option>
            ))}
          </select>
          <button
            type="button"
            onClick={() => go({ day: '', source: '', ctv: '' })}
            className="px-3 py-2 rounded-lg border border-slate-300 text-xs font-semibold text-slate-600"
          >
            Xóa lọc
          </button>
        </div>
      </details>

      {found && <p className="text-xs text-slate-500">Kết quả tra (30 ngày gần nhất): {found.length} đơn.</p>}

      {rows.length === 0 ? (
        <div className="p-4 text-center bg-slate-50 border border-slate-200 rounded-xl text-xs text-slate-500">
          Không có đơn nào theo bộ lọc này.
        </div>
      ) : (
        <div className="space-y-2">
          {rowsMore.visible.map((o) => (
            <div key={o.code} className="p-3 rounded-lg border border-slate-200 text-xs">
              <div className="flex flex-wrap items-center gap-2">
                <span className="font-bold text-imperial-800">{o.code}</span>
                <span className={`px-2 py-0.5 rounded font-bold ${STATUS_TONE[o.status] ?? 'bg-slate-100'}`}>
                  {o.status}
                </span>
                {!o.paid && o.status !== 'Hủy' && (
                  <span className="px-2 py-0.5 rounded bg-rose-100 text-rose-800 font-bold">
                    CHƯA THU TIỀN
                  </span>
                )}
                {o.waiveStatus === 'cho_duyet' && (
                  <span className="px-2 py-0.5 rounded bg-amber-200 text-amber-900 font-bold">
                    CHỜ DUYỆT MIỄN
                  </span>
                )}
                <span className="text-slate-500 ml-auto">{formatTimeDate(o.createdAt)}</span>
              </div>
              <div className="mt-1 text-slate-700">
                <b>{o.customerName || 'Khách lẻ'}</b>
                {o.phoneMasked ? ` · ${o.phoneMasked}` : ''} · {o.routeName.replace(/\s*\(.*\)\s*$/, '')} ·{' '}
                {o.guests} khách · {o.vehicles} xe{o.cars ? ` (${o.cars})` : ''}
              </div>
              {o.status === 'Đang chạy' && o.startedAt && (
                <RunningClock
                  routeName={o.routeName}
                  durationMin={routes.find((r) => r.name === o.routeName)?.durationMin ?? null}
                  startedAt={o.startedAt}
                />
              )}
              {o.drivers && (
                <div className="mt-1 rounded-lg border border-blue-300 bg-blue-50 p-2 text-slate-900">
                  🚗 Xe <b>{o.cars || '—'}</b> · 🧑‍✈️ Lái xe: <b>{o.drivers}</b>
                  {o.startedAt ? ` · đón ${formatTimeDate(o.startedAt)}` : ''}
                  {o.dropoffAt ? ` · trả ${formatTimeDate(o.dropoffAt)}` : ''}
                  {o.dropoffPlace ? ` · 📍 ${o.dropoffPlace}` : ''}
                </div>
              )}
              <div className="mt-0.5 text-slate-500">
                {o.overtime
                  ? `Vé ${formatVnd(o.amount - o.overtime.amount)} + bù giờ ${formatVnd(o.overtime.amount)} = ${formatVnd(o.amount)}`
                  : formatVnd(o.amount)}{' '}
                · {o.paymentMethod || '—'} · {o.source || '—'}
                {o.ctvCode ? ` · CTV ${o.ctvCode}` : ''}
                {o.counter ? ` · ${o.counter}` : ''}
              </div>
              {o.overtime && <OvertimeLine code={o.code} overtime={o.overtime} />}
              <div className="mt-2 flex flex-wrap gap-2">
                <button
                  type="button"
                  onClick={() => window.open(`/in/ve/${encodeURIComponent(o.code)}`, '_blank')}
                  className="px-4 py-2 rounded-lg bg-imperial-700 text-white font-bold"
                >
                  🖨️ In vé
                </button>
                <button
                  type="button"
                  title="In vé không có mã QR, dùng khi bán lại vé cho khách mới"
                  onClick={() => window.open(`/in/ve/${encodeURIComponent(o.code)}?noqr=1`, '_blank')}
                  className="px-4 py-2 rounded-lg border-2 border-amber-400 bg-amber-50 font-bold"
                >
                  🖨️ In không QR
                </button>
                {canReceiveCash &&
                  !o.paid &&
                  o.status !== 'Hủy' &&
                  o.paymentMethod === 'Tiền mặt (lái xe thu)' && (
                    <button
                      type="button"
                      disabled={pending}
                      onClick={() => receiveCash(o.code)}
                      className="px-4 py-2 rounded-lg bg-emerald-600 text-white font-bold disabled:opacity-60"
                    >
                      ✓ Đã nhận tiền {formatVnd(o.amount)} từ lái xe
                    </button>
                  )}
                {o.hasPhoto && (
                  <button
                    type="button"
                    disabled={pending}
                    onClick={() => viewPhotos(o)}
                    className="px-3 py-1.5 rounded-lg border border-slate-300 bg-white font-semibold"
                  >
                    📷 Ảnh vé &amp; ảnh trả khách
                  </button>
                )}
                {((canChange && routes.length > 0 && canChangeStatus(o.status)) ||
                  (canCancel && canCancelStatus(o.status))) && (
                  <details className="relative">
                    <summary className="list-none cursor-pointer px-3 py-2 rounded-lg border border-slate-300 bg-white font-semibold select-none">
                      ⋯ Thêm
                    </summary>
                    <div className="mt-2 flex flex-wrap gap-2">
                      {canChange && routes.length > 0 && canChangeStatus(o.status) && (
                        <button
                          type="button"
                          onClick={() => openChange(o)}
                          className="px-3 py-1.5 rounded-lg border border-slate-300 bg-white font-semibold"
                        >
                          ✎ Đổi gói / số khách
                        </button>
                      )}
                      {canCancel && canCancelStatus(o.status) && (
                        <button
                          type="button"
                          onClick={() => {
                            setCancelling(o)
                            setReason('')
                          }}
                          className="px-3 py-1.5 rounded-lg border border-rose-300 bg-white text-rose-700 font-semibold"
                        >
                          ✕ Hủy đơn
                        </button>
                      )}
                    </div>
                  </details>
                )}
              </div>
            </div>
          ))}
          <ShowMore remaining={rowsMore.remaining} onMore={rowsMore.more} />
        </div>
      )}

      <Modal
        open={selling}
        onClose={() => setSelling(false)}
        title="Tạo khách hàng & xuất vé"
        size="max-w-3xl"
      >
        {sellForm}
      </Modal>

      <Modal
        open={Boolean(photos)}
        onClose={() => setPhotos(null)}
        title={`Ảnh trả khách · ${photos?.code ?? ''}`}
        size="max-w-2xl"
      >
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          {(
            [
              ['🎫 Vé lúc đón khách', photos?.pickup ?? []],
              ['📷 Khách xuống xe', photos?.dropoff ?? []],
            ] as const
          ).map(([title, urls]) => (
            <div key={title} className="space-y-2">
              <div className="text-xs font-bold text-slate-700">{title}</div>
              {urls.length === 0 ? (
                <div className="p-4 text-center text-xs bg-amber-50 border border-amber-200 rounded-lg text-amber-800">
                  Chưa có ảnh
                </div>
              ) : (
                urls.map((u) => (
                  // biome-ignore lint/performance/noImgElement: ảnh riêng tư, không qua tối ưu ảnh của Next
                  <img key={u} src={u} alt={title} className="w-full rounded-lg border border-slate-200" />
                ))
              )}
            </div>
          ))}
          <p className="sm:col-span-2 text-[11px] text-slate-500">
            Đối chiếu: mã vé ở ảnh đầu phải khớp mã đơn; số khách và xe ở hai ảnh phải giống nhau.
          </p>
        </div>
      </Modal>

      <Modal
        open={Boolean(cancelling)}
        onClose={() => setCancelling(null)}
        title={`Hủy đơn · ${cancelling?.code ?? ''}`}
      >
        {cancelling && (
          <div className="space-y-3 text-sm">
            {cancelling.paid && (
              <div className="p-3 rounded-xl bg-rose-50 border border-rose-200 text-rose-800 text-xs font-semibold">
                Đơn đã thu {formatVnd(cancelling.amount)}. Hủy xong hoàn 100% cho khách và thu lại vé giấy
                (nếu đã in) — quét QR trên vé sẽ hiện "VÉ ĐÃ HỦY". Xe đã gán trả về hàng cho khách kế tiếp.
              </div>
            )}
            <label htmlFor="cancel-reason" className="block text-xs font-bold text-slate-700">
              Lý do hủy
            </label>
            <input
              id="cancel-reason"
              value={reason}
              maxLength={300}
              onChange={(e) => setReason(e.target.value)}
              className="w-full px-3 py-2 rounded-xl border border-slate-300"
              placeholder="VD: khách đổi ý, nhập nhầm số khách"
            />
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setCancelling(null)}
                className="flex-1 py-2.5 rounded-xl border border-slate-300 bg-white font-bold text-slate-700"
              >
                Giữ đơn
              </button>
              <button
                type="button"
                disabled={pending || reason.trim().length < 3}
                onClick={doCancel}
                className="flex-[2] py-2.5 rounded-xl bg-rose-600 text-white font-extrabold disabled:opacity-50"
              >
                Hủy đơn này
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal
        open={Boolean(changing)}
        onClose={() => setChanging(null)}
        title={`Đổi gói / số khách · ${changing?.code ?? ''}`}
      >
        {changing && (
          <div className="space-y-3 text-sm">
            <div className="p-3 rounded-xl bg-slate-50 border border-slate-200 text-xs text-slate-700">
              Hiện tại: <b>{changing.routeName}</b> · {changing.guests} khách · {changing.vehicles} xe ·{' '}
              <b>{formatVnd(changing.amount)}</b>. Chỉ đổi được khi xe chưa chạy.
            </div>
            <label htmlFor="chg-route" className="block text-xs font-bold text-slate-700">
              Gói mới
            </label>
            <select
              id="chg-route"
              value={newRoute}
              onChange={(e) => setNewRoute(e.target.value)}
              className="w-full px-3 py-2 rounded-xl border border-slate-300 bg-white"
            >
              {!chosenRoute && <option value="">— chọn gói —</option>}
              {routes.map((r) => (
                <option key={r.code} value={r.code}>
                  {r.name} · {formatVnd(r.price)}
                </option>
              ))}
            </select>
            <label htmlFor="chg-guests" className="block text-xs font-bold text-slate-700">
              Số khách mới
            </label>
            <input
              id="chg-guests"
              inputMode="numeric"
              value={newGuests}
              onChange={(e) => setNewGuests(e.target.value.replace(/\D/g, '').slice(0, 2))}
              className="w-full px-3 py-2 rounded-xl border border-slate-300"
            />
            {preview && !sameAsNow && (
              <div
                className={`p-3 rounded-xl border text-xs font-semibold ${
                  delta > 0
                    ? 'bg-amber-50 border-amber-200 text-amber-900'
                    : delta < 0
                      ? 'bg-rose-50 border-rose-200 text-rose-800'
                      : 'bg-emerald-50 border-emerald-200 text-emerald-800'
                }`}
              >
                Dự kiến {preview.vehicles} xe · {formatVnd(preview.amount)} (máy chủ tính lại khi lưu).{' '}
                {delta > 0 && `Khách trả thêm ${formatVnd(delta)}.`}
                {delta < 0 && `Phải hoàn ${formatVnd(-delta)} cho khách — chỉ Giám đốc được giảm tiền.`}
                {delta === 0 && 'Tiền không đổi.'}
                {preview.vehicles !== changing.vehicles &&
                  changing.cars &&
                  ' Số xe đổi: lái xe đang ra đón sẽ quay lại đúng vị trí cũ trong hàng.'}
              </div>
            )}
            {delta > 0 && (
              <div className="flex gap-2">
                {(['Tiền mặt', 'Chuyển khoản QR'] as const).map((m) => (
                  <button
                    key={m}
                    type="button"
                    onClick={() => setChangePay(m)}
                    className={`flex-1 py-2 rounded-lg border text-xs font-bold ${
                      changePay === m
                        ? 'border-imperial-600 bg-imperial-50 text-imperial-900'
                        : 'border-slate-300 bg-white text-slate-700'
                    }`}
                  >
                    Thu thêm: {m}
                  </button>
                ))}
              </div>
            )}
            <label htmlFor="chg-reason" className="block text-xs font-bold text-slate-700">
              Lý do đổi
            </label>
            <input
              id="chg-reason"
              value={changeReason}
              maxLength={300}
              onChange={(e) => setChangeReason(e.target.value)}
              className="w-full px-3 py-2 rounded-xl border border-slate-300"
              placeholder="VD: khách muốn đi gói dài hơn, thêm người"
            />
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setChanging(null)}
                className="flex-1 py-2.5 rounded-xl border border-slate-300 bg-white font-bold text-slate-700"
              >
                Không đổi
              </button>
              <button
                type="button"
                disabled={
                  pending ||
                  !preview ||
                  sameAsNow ||
                  changeReason.trim().length < 3 ||
                  (delta > 0 && changePay === '')
                }
                onClick={doChange}
                className="flex-[2] py-2.5 rounded-xl bg-imperial-700 text-white font-extrabold disabled:opacity-50"
              >
                Lưu thay đổi
              </button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
