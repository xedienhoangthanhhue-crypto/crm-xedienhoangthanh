'use client'

import { useRouter } from 'next/navigation'
import { useEffect, useRef, useState, useTransition } from 'react'
import {
  AskCancelForm,
  askCancelOvertimeAction,
  WAIVE_APPROVER,
  type WaiveRequest,
  withdrawCancelAction,
} from '@/features/dispatch'
import { receiveOvertimeAction, retryOvertimeInvoiceAction } from '@/features/finance'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { optionalInvoiceEmail } from '@/shared/lib/invoice-email'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { type Bank, vietQrUrl } from '../domain/receipt'
import { COUNTER_KEY, COUNTERS, overtimeLevel, PAYMENTS, type Payment } from '../domain/sale'
import type { OvertimeDone, OvertimeDue, OvertimeRate } from '../domain/types'
import { OvertimeAnswers } from './overtime-answers'

type Counter = (typeof COUNTERS)[number]['value']
const slipUrl = (code: string) => `/in/ve/${encodeURIComponent(code)}?mode=bugio&print=1`
const POPUP = 'width=420,height=700'
const rangeLabel = (rates: OvertimeRate[], i: number) => {
  const from = rates[i]?.fromMin
  const next = rates[i + 1]?.fromMin
  return next ? `Trễ ${from}–${next - 1} phút` : `Trễ từ ${from} phút`
}
const missingInvoice = (d: OvertimeDone) => !d.invoiceNo && !d.inTicketInvoice

/**
 * Khung "BÙ GIỜ" dưới các gói vé (chủ chốt 25/12/2026): mỗi mức trễ là một ô như ô vé, nằm khung riêng để khỏi nhầm.
 * Lái xe trả khách trễ giờ thì ô đúng mức chuyển đỏ kèm số xe; bấm ô là thu của xe đó.
 * Bình thường thu gọn còn 1 dòng; có xe cần thu thì tự mở, thu xong tự gọn lại (chủ yêu cầu 26/12/2026).
 * Quầy chỉ chọn cách khách trả; số phút và số tiền do máy chủ chốt, quầy không sửa / miễn được.
 * Bất khả kháng thì gửi điều hành duyệt hủy kèm lý do (chủ chốt 26/12/2026); được đồng ý thì tiền mới về 0.
 */
export function OvertimeCollectPanel({
  due,
  done: collected,
  rates,
  bank,
  requests,
  canAsk,
}: {
  due: OvertimeDue[]
  done: OvertimeDone[]
  rates: OvertimeRate[]
  bank: Bank | null
  requests: WaiveRequest[]
  canAsk: boolean
}) {
  const done = collected.filter((d) => d.todayTrip)
  const old = collected.filter((d) => !d.todayTrip)
  const toast = useToast()
  const router = useRouter()
  const [pending, start] = useTransition()
  const [open, setOpen] = useState(false)
  const [target, setTarget] = useState<OvertimeDue | null>(null)
  /** Mức vừa bấm; null = xem tất cả */
  const [level, setLevel] = useState<number | null>(null)
  const [method, setMethod] = useState<Payment>('Tiền mặt')
  const [counter, setCounter] = useState<Counter>(COUNTERS[0].value)
  const [email, setEmail] = useState('')
  /** Lỗi lúc thu: hiện trong khung, vì thông báo góc màn hình bị khung che mờ */
  const [error, setError] = useState('')
  /** Đang ghi lý do xin hủy thay vì thu tiền */
  const [asking, setAsking] = useState(false)
  /** Quầy tự bấm Mở / Thu gọn; số xe cần thu đổi thì bỏ, quay về tự động */
  const [manual, setManual] = useState<{ count: number; open: boolean } | null>(null)
  const busy = useRef(false)

  const payable = due.filter((r) => !r.pendingApproval)
  const waiting = due.length - payable.length
  const total = payable.reduce((s, r) => s + r.amount, 0)
  const requestOf = (code: string) => requests.find((r) => r.code === code)

  // Màn hình tự tải lại mỗi 15 giây: yêu cầu nào vừa được trả lời thì báo quầy ngay
  const known = useRef(new Map(requests.map((r) => [r.code, r.status])))
  useEffect(() => {
    for (const r of requests) {
      if (known.current.get(r.code) !== 'cho_duyet' || r.status === 'cho_duyet') continue
      if (r.status === 'da_duyet')
        toast(`✅ Xe ${r.cars}: đồng ý hủy ${formatVnd(r.amount)}, không thu`, 'success')
      else toast(`Xe ${r.cars}: không đồng ý hủy, thu đủ ${formatVnd(r.amount)}`, 'warning')
    }
    known.current = new Map(requests.map((r) => [r.code, r.status]))
  }, [requests, toast])
  const noInvoice = done.filter(missingInvoice).length

  function close() {
    setOpen(false)
    setTarget(null)
    setLevel(null)
  }

  function openLevel(fromMin: number) {
    const cars = due.filter((d) => overtimeLevel(rates, d.minutes) === fromMin)
    const only = cars.length === 1 ? cars[0] : undefined
    setLevel(fromMin)
    if (only && !only.pendingApproval) pick(only)
    setOpen(true)
  }

  function pick(r: OvertimeDue) {
    const saved = localStorage.getItem(COUNTER_KEY)
    setCounter(COUNTERS.find((c) => c.value === saved)?.value ?? COUNTERS[0].value)
    setMethod('Tiền mặt')
    setEmail('')
    setError('')
    setAsking(false)
    setTarget(r)
  }

  function ask(reason: string) {
    if (!target || busy.current) return
    setError('')
    busy.current = true
    const { code, cars } = target
    start(async () => {
      try {
        const res = await safeAction(askCancelOvertimeAction({ code, reason }))
        if (!res.ok) {
          setError(res.error)
          return
        }
        setTarget(null)
        setLevel(null)
        toast(
          res.data.applied
            ? `Đã hủy bù giờ xe ${cars}, không thu tiền`
            : `Đã gửi ${WAIVE_APPROVER}. Chờ trả lời rồi hãy cho khách đi`,
          res.data.applied ? 'success' : 'warning',
        )
        router.refresh()
      } finally {
        busy.current = false
      }
    })
  }

  function withdraw(r: OvertimeDue) {
    if (busy.current) return
    busy.current = true
    start(async () => {
      try {
        const res = await safeAction(withdrawCancelAction({ code: r.code }))
        if (!res.ok) {
          toast(res.error, 'error')
          router.refresh()
          return
        }
        pick({ ...r, pendingApproval: false })
        router.refresh()
      } finally {
        busy.current = false
      }
    })
  }

  function collect() {
    if (!target || busy.current) return
    const mail = optionalInvoiceEmail.safeParse(email)
    if (!mail.success) {
      setError(mail.error.issues[0]?.message ?? 'Email nhận hóa đơn sai định dạng')
      return
    }
    setError('')
    busy.current = true
    const code = target.code
    // Mở sẵn cửa sổ in ngay lúc bấm (trình duyệt chặn nếu mở sau khi chờ máy chủ); lưu xong mới nạp vé
    const win = window.open('', '_blank', POPUP)
    if (win) win.document.write('<p style="font:16px sans-serif;padding:16px">Đang lưu vé bù giờ…</p>')
    start(async () => {
      try {
        const res = await safeAction(
          receiveOvertimeAction({ code, method, counter, email: mail.data || undefined }),
        )
        if (!res.ok) {
          win?.close()
          setError(res.error)
          return
        }
        setTarget(null)
        setLevel(null)
        const inv = res.data.invoice
        toast(
          inv.status === 'da_phat_hanh'
            ? `Đã thu bù giờ ${code}, hóa đơn số ${inv.invoiceNo}${mail.data ? ' (có email khách)' : ''}`
            : `Đã thu bù giờ ${code}`,
          'success',
        )
        if (inv.status !== 'da_phat_hanh')
          toast(
            `Bù giờ ${code} CHƯA có hóa đơn${inv.message ? `: ${inv.message}` : ''}. Tiền đã ghi thu, đừng thu lại.`,
            'warning',
          )
        if (win) win.location.href = slipUrl(code)
        else toast('Trình duyệt chặn cửa sổ in, bấm "In lại" ở mục Đã thu hôm nay', 'warning')
        router.refresh()
      } finally {
        busy.current = false
      }
    })
  }

  function retryInvoice(code: string) {
    if (busy.current) return
    busy.current = true
    start(async () => {
      try {
        const res = await safeAction(retryOvertimeInvoiceAction({ code }))
        if (!res.ok) {
          toast(res.error, 'error')
          return
        }
        const inv = res.data.invoice
        if (inv.status === 'da_phat_hanh') toast(`Đã xuất hóa đơn số ${inv.invoiceNo}`, 'success')
        else toast(inv.message ?? 'Chưa xuất được hóa đơn, báo kế toán', 'warning')
        router.refresh()
      } finally {
        busy.current = false
      }
    })
  }

  const qr = target ? vietQrUrl(bank, target.amount, `${target.code} tien bu gio`) : ''
  const hot = due.length > 0
  const expanded = manual?.count === due.length ? manual.open : hot
  const shown = level === null ? due : due.filter((d) => overtimeLevel(rates, d.minutes) === level)
  const levelIndex = rates.findIndex((r) => r.fromMin === level)

  return (
    <div data-no-sell-key className="mt-2">
      <div
        className={`rounded-xl border-2 border-dashed ${hot ? 'border-rose-500 bg-rose-50/60' : 'border-amber-400 bg-amber-50/60'}`}
      >
        <button
          type="button"
          aria-expanded={expanded}
          onClick={() => setManual({ count: due.length, open: !expanded })}
          className="w-full flex items-center gap-2 px-3 py-2.5 text-left"
        >
          <span className="flex-1 min-w-0 text-xs font-bold">
            <span className="font-extrabold text-slate-900">⏱️ BÙ GIỜ</span>
            <span className={hot ? 'text-rose-700' : 'text-slate-600'}>
              {' · '}
              {payable.length > 0
                ? `${payable.length} xe cần thu · ${formatVnd(total)}`
                : waiting === 0 && 'Chưa có xe nào cần thu'}
              {payable.length > 0 && waiting > 0 && ' · '}
              {waiting > 0 && `${waiting} xe chờ trả lời xin hủy`}
            </span>
            {noInvoice > 0 && (
              <span className="block text-rose-700">⚠️ {noInvoice} khoản chưa có hóa đơn</span>
            )}
          </span>
          <span className="text-xs font-bold whitespace-nowrap text-slate-700">
            {expanded ? 'Thu gọn ▲' : 'Mở ▼'}
          </span>
        </button>
        {expanded && (
          <div className="px-3 pb-3">
            <div className="grid grid-cols-2 md:grid-cols-3 gap-2">
              {rates.map((r, i) => {
                const cars = due.filter((d) => overtimeLevel(rates, d.minutes) === r.fromMin)
                const on = cars.length > 0
                return (
                  <button
                    key={r.fromMin}
                    type="button"
                    onClick={() => openLevel(r.fromMin)}
                    className={`p-2.5 rounded-xl border-2 text-left bg-white ${on ? 'border-rose-600 ring-2 ring-rose-300' : 'border-amber-200 hover:border-amber-500'}`}
                  >
                    <div className="text-xs font-bold text-slate-900 leading-tight">
                      (Bù giờ) {rangeLabel(rates, i)}
                    </div>
                    <div className={`text-sm font-extrabold mt-1 ${on ? 'text-rose-700' : 'text-amber-800'}`}>
                      {formatVnd(r.amount)}
                    </div>
                    {on && (
                      <div className="text-[11px] font-bold text-rose-700">
                        👉 Xe {cars.map((d) => d.cars || '—').join(', ')}
                      </div>
                    )}
                  </button>
                )
              })}
            </div>
            <button
              type="button"
              onClick={() => setOpen(true)}
              className="mt-2 w-full px-3 py-2 rounded-lg text-xs font-bold bg-white border border-slate-300 text-slate-700"
            >
              Xem tất cả / In lại
            </button>
          </div>
        )}
      </div>

      <Modal
        open={open}
        onClose={close}
        title={
          target
            ? `${asking ? 'Xin hủy bù giờ' : 'Thu bù giờ'} · ${target.code}`
            : levelIndex >= 0
              ? `⏱️ Bù giờ · ${rangeLabel(rates, levelIndex)}`
              : '⏱️ Bù giờ hôm nay'
        }
        size="max-w-md"
      >
        {target && asking ? (
          <AskCancelForm
            target={target}
            pending={pending}
            error={error}
            onSend={ask}
            onBack={() => {
              setAsking(false)
              setError('')
            }}
          />
        ) : target ? (
          <div className="space-y-3 text-sm">
            <div className="text-center">
              <div className="text-xs text-slate-600">
                Xe {target.cars || '—'}
                {target.drivers ? ` · ${target.drivers}` : ''}
              </div>
              <div className="font-bold text-rose-700">
                Trễ {target.minutes} phút · tính {target.billedMin} phút
              </div>
              <div className="text-4xl font-extrabold text-slate-900 my-1">{formatVnd(target.amount)}</div>
              {target.company && (
                <div className="text-xs text-slate-600">Hóa đơn ghi tên: {target.company}</div>
              )}
            </div>
            <div className="grid grid-cols-2 gap-2">
              {PAYMENTS.map((p) => (
                <button
                  key={p}
                  type="button"
                  aria-pressed={method === p}
                  onClick={() => setMethod(p)}
                  className={`py-3 rounded-xl border-2 font-bold ${method === p ? 'border-imperial-700 bg-purple-50 text-imperial-800' : 'border-slate-200 text-slate-500'}`}
                >
                  {p === 'Tiền mặt' ? '💵 Tiền mặt' : '🏦 Chuyển khoản'}
                </button>
              ))}
            </div>
            {method !== 'Tiền mặt' && (
              <div className="text-center">
                {qr ? (
                  // biome-ignore lint/performance/noImgElement: ảnh QR VietQR từ dịch vụ ngoài
                  <img src={qr} alt="QR chuyển khoản bù giờ" className="mx-auto w-52 h-auto" />
                ) : (
                  <p className="p-3 rounded-lg bg-amber-50 text-amber-800 text-xs">
                    Chưa cài tài khoản nhận chuyển khoản (Cài đặt).
                  </p>
                )}
                <p className="text-xs text-rose-700 font-semibold">Thấy tiền về rồi mới bấm nút dưới.</p>
              </div>
            )}
            <label className="flex items-center gap-2 text-xs font-semibold text-slate-600">
              📍 Thu tại quầy
              <select
                value={counter}
                onChange={(e) => {
                  const c = COUNTERS.find((x) => x.value === e.target.value)
                  if (c) setCounter(c.value)
                }}
                className="flex-1 px-2 py-2 rounded-lg border border-slate-300 bg-white"
              >
                {COUNTERS.map((c) => (
                  <option key={c.value} value={c.value}>
                    {c.value}
                  </option>
                ))}
              </select>
            </label>
            <label className="block text-xs font-semibold text-slate-600">
              📧 Email nhận hóa đơn (khách cần thì nhập)
              <input
                value={email}
                onChange={(e) => {
                  setEmail(e.target.value)
                  setError('')
                }}
                type="email"
                inputMode="email"
                autoComplete="off"
                maxLength={120}
                placeholder="Không cần thì để trống"
                className="mt-1 w-full px-3 py-2.5 rounded-lg border border-slate-300 bg-white text-base font-normal text-slate-900"
              />
            </label>
            {error && (
              <p role="alert" className="p-3 rounded-lg bg-rose-50 text-rose-700 text-sm font-bold">
                ⚠️ {error}
              </p>
            )}
            <button
              type="button"
              disabled={pending}
              onClick={collect}
              className="w-full py-4 rounded-xl bg-emerald-600 text-white text-base font-extrabold disabled:opacity-60"
            >
              {pending ? 'ĐANG LƯU…' : '✅ ĐÃ THU TIỀN & IN VÉ BÙ GIỜ'}
            </button>
            {canAsk && !requestOf(target.code) && (
              <button
                type="button"
                disabled={pending}
                onClick={() => {
                  setError('')
                  setAsking(true)
                }}
                className="w-full min-h-11 px-3 py-2 rounded-xl border-2 border-amber-500 bg-white text-amber-900 text-sm font-bold disabled:opacity-60"
              >
                📨 Bất khả kháng: gửi {WAIVE_APPROVER} duyệt hủy
              </button>
            )}
            {requestOf(target.code)?.status === 'tu_choi' && (
              <p className="p-3 rounded-lg bg-rose-50 text-rose-700 text-xs font-bold">
                Đã xin hủy, không được đồng ý: {requestOf(target.code)?.note || 'không ghi lý do'}. Thu đủ
                tiền.
              </p>
            )}
            <button
              type="button"
              disabled={pending}
              onClick={() => {
                setTarget(null)
                setLevel(null)
              }}
              className="w-full py-2 text-xs font-bold text-slate-600 underline"
            >
              Quay lại danh sách
            </button>
          </div>
        ) : (
          <div className="space-y-3 text-sm">
            <div>
              <div className="text-xs font-bold text-slate-500 mb-1.5">CẦN THU ({shown.length})</div>
              {shown.length === 0 && (
                <p className="p-3 rounded-xl bg-slate-50 text-xs text-slate-600">
                  Chưa có xe nào{level === null ? '' : ' trễ mức này'}. Nhắc lái xe bấm TRẢ KHÁCH, xe sẽ tự
                  hiện ở đây rồi mới thu.
                </p>
              )}
              <div className="space-y-2">
                {shown.map((r) => (
                  <div
                    key={r.code}
                    className="flex items-center gap-3 p-3 rounded-xl border border-rose-300 bg-rose-50"
                  >
                    <div className="flex-1 min-w-0 text-xs text-slate-600">
                      <div className="font-extrabold text-sm text-slate-900">
                        Xe {r.cars || '—'}
                        {r.drivers ? ` · ${r.drivers}` : ''}
                      </div>
                      <div className="font-bold text-rose-700">
                        Trễ {r.minutes} phút · tính {r.billedMin} phút
                      </div>
                      <div className="truncate">
                        {r.code} · về lúc {formatTimeDate(r.endedAt).split(' ')[0]}
                      </div>
                    </div>
                    {r.pendingApproval ? (
                      <div className="text-center text-xs font-bold text-amber-800">
                        ⏳ Chờ {WAIVE_APPROVER} duyệt
                        {canAsk && (
                          <button
                            type="button"
                            disabled={pending}
                            onClick={() => withdraw(r)}
                            className="mt-1.5 block w-full min-h-11 px-2.5 rounded-lg border-2 border-slate-300 bg-white text-slate-700 disabled:opacity-60"
                          >
                            Khách trả tiền, thu luôn
                          </button>
                        )}
                      </div>
                    ) : (
                      <button
                        type="button"
                        disabled={pending}
                        onClick={() => pick(r)}
                        className="px-3 py-3 rounded-xl bg-emerald-600 text-white text-sm font-extrabold whitespace-nowrap disabled:opacity-60"
                      >
                        THU {formatVnd(r.amount)}
                      </button>
                    )}
                  </div>
                ))}
              </div>
            </div>
            {level !== null && (
              <button
                type="button"
                onClick={() => setLevel(null)}
                className="w-full py-2 text-xs font-bold text-slate-600 underline"
              >
                Xem tất cả xe trễ giờ hôm nay
              </button>
            )}
            {level === null && <OvertimeAnswers requests={requests} />}
            {level === null && done.length > 0 && (
              <div>
                <div className="text-xs font-bold text-slate-500 mb-1.5">
                  ĐÃ THU HÔM NAY ({done.length}) · {formatVnd(done.reduce((s, d) => s + d.amount, 0))}
                </div>
                <div className="space-y-1.5">
                  {done.map((d) => (
                    <div
                      key={d.code}
                      className="flex items-center gap-2 p-2 rounded-lg bg-white border border-slate-200 text-xs"
                    >
                      <span className="flex-1 min-w-0">
                        <span className="block">
                          Xe {d.cars || '—'} · <b>{formatVnd(d.amount)}</b>
                        </span>
                        <span className="block text-slate-500">{d.code}</span>
                        {missingInvoice(d) ? (
                          <span className="block font-bold text-rose-700">⚠️ CHƯA CÓ HÓA ĐƠN</span>
                        ) : (
                          <span className="block text-slate-500">
                            {d.invoiceNo ? `Hóa đơn ${d.invoiceNo}` : 'Đã gồm trong hóa đơn vé'}
                          </span>
                        )}
                      </span>
                      {missingInvoice(d) && d.canInvoice && (
                        <button
                          type="button"
                          disabled={pending}
                          onClick={() => retryInvoice(d.code)}
                          className="px-2.5 py-1.5 rounded-lg bg-rose-600 text-white font-bold disabled:opacity-60"
                        >
                          Xuất hóa đơn
                        </button>
                      )}
                      <button
                        type="button"
                        onClick={() => window.open(slipUrl(d.code), '_blank', POPUP)}
                        className="px-2.5 py-1.5 rounded-lg border border-slate-300 font-bold"
                      >
                        In lại
                      </button>
                    </div>
                  ))}
                </div>
              </div>
            )}
            {level === null && old.length > 0 && (
              <p className="p-2 rounded-lg bg-slate-50 text-[11px] text-slate-600">
                Ngoài ra có {old.length} khoản của chuyến ngày trước, hôm nay mới ghi nhận (
                {formatVnd(old.reduce((s, d) => s + d.amount, 0))}). Kế toán xử lý, quầy không cần bấm gì.
              </p>
            )}
            {level === null && rates.length > 0 && (
              <div>
                <div className="text-xs font-bold text-slate-500 mb-1.5">BẢNG GIÁ (mỗi xe)</div>
                <div className="grid grid-cols-3 gap-1.5 text-center text-xs">
                  {rates.map((r, i) => {
                    const next = rates[i + 1]
                    return (
                      <div key={r.fromMin} className="p-1.5 rounded-lg bg-slate-50 border border-slate-200">
                        <div className="text-slate-600">
                          {next ? `Trễ ${r.fromMin}–${next.fromMin - 1}'` : `Trễ từ ${r.fromMin}'`}
                        </div>
                        <div className="font-extrabold text-slate-900">{formatVnd(r.amount)}</div>
                      </div>
                    )
                  })}
                </div>
                {rates[0] && (
                  <p className="mt-1.5 text-[11px] text-slate-500">
                    Trễ tới {rates[0].fromMin - 1} phút không thu. Quầy không tự miễn; bất khả kháng thì bấm
                    vào xe, chọn gửi {WAIVE_APPROVER} duyệt hủy.
                  </p>
                )}
              </div>
            )}
          </div>
        )}
      </Modal>
    </div>
  )
}
