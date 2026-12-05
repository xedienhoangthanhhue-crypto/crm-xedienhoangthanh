'use client'

import { useRouter } from 'next/navigation'
import { type ReactNode, useEffect, useState, useTransition } from 'react'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { cancelOrderAction, orderPhotosAction, searchOrdersAction } from '../actions'
import { canCancelStatus, FILTERS, type OrderFilter, type OrderItem, STATUS_TONE } from '../domain/ticketing'

type Props = {
  orders: OrderItem[]
  filter: OrderFilter
  day: string
  source: string
  ctv: string
  sources: { value: string; label: string }[]
  ctvs: { code: string; name: string }[]
  canCancel: boolean
  canSell: boolean
  /** Biểu mẫu bán vé (dùng chung với Bán nhanh) hiện trong hộp "Tạo khách hàng & xuất vé". */
  sellForm: ReactNode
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

  // đổi bộ lọc / làm mới dữ liệu máy chủ → bỏ kết quả tra cũ
  // biome-ignore lint/correctness/useExhaustiveDependencies: chỉ cần chạy khi danh sách từ máy chủ đổi
  useEffect(() => setFound(null), [orders])

  const rows = found ?? orders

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
      const res = await searchOrdersAction({ filter: 'tat_ca', q: text })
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
      const res = await orderPhotosAction(o.code)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setPhotos({ code: o.code, ...res.data })
    })
  }

  function doCancel() {
    if (!cancelling) return
    const o = cancelling
    start(async () => {
      const res = await cancelOrderAction({ code: o.code, reason: reason.trim() })
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setCancelling(null)
      setReason('')
      toast(
        res.data.paid
          ? `Đã hủy ${o.code}. Đơn đã thu ${formatVnd(res.data.amount)} — hoàn tiền cho khách và báo kế toán.`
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

      <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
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
        <select aria-label="CTV" value={ctv} onChange={(e) => go({ ctv: e.target.value })} className={field}>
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
      {found && <p className="text-xs text-slate-500">Kết quả tra (30 ngày gần nhất): {found.length} đơn.</p>}

      {rows.length === 0 ? (
        <div className="p-4 text-center bg-slate-50 border border-slate-200 rounded-xl text-xs text-slate-500">
          Không có đơn nào theo bộ lọc này.
        </div>
      ) : (
        <div className="space-y-2">
          {rows.map((o) => (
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
              {o.drivers && (
                <div className="mt-0.5 text-slate-700">
                  🧑‍✈️ Lái xe: <b>{o.drivers}</b>
                  {o.startedAt ? ` · đón ${formatTimeDate(o.startedAt)}` : ''}
                  {o.dropoffAt ? ` · trả ${formatTimeDate(o.dropoffAt)}` : ''}
                  {o.dropoffPlace ? ` · 📍 ${o.dropoffPlace}` : ''}
                </div>
              )}
              <div className="mt-0.5 text-slate-500">
                {formatVnd(o.amount)} · {o.paymentMethod || '—'} · {o.source || '—'}
                {o.ctvCode ? ` · CTV ${o.ctvCode}` : ''}
                {o.counter ? ` · ${o.counter}` : ''}
              </div>
              <div className="mt-2 flex flex-wrap gap-2">
                <button
                  type="button"
                  onClick={() => window.open(`/in/ve/${encodeURIComponent(o.code)}`, '_blank')}
                  className="px-3 py-1.5 rounded-lg border border-slate-300 bg-white font-semibold"
                >
                  🖨️ In vé
                </button>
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
            </div>
          ))}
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
                  // biome-ignore lint/performance/noImgElement: ảnh riêng tư ký ngắn hạn, không qua tối ưu ảnh của Next
                  <img key={u} src={u} alt={title} className="w-full rounded-lg border border-slate-200" />
                ))
              )}
            </div>
          ))}
          <p className="sm:col-span-2 text-[11px] text-slate-500">
            Đối chiếu: mã vé ở ảnh đầu phải khớp mã đơn; số khách và xe ở hai ảnh phải giống nhau. Link xem
            chỉ có hiệu lực vài phút.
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
                Đơn đã thu {formatVnd(cancelling.amount)}. Hủy xong phải hoàn tiền cho khách và báo kế toán.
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
    </div>
  )
}
