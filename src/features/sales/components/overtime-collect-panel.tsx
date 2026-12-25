'use client'

import { useRouter } from 'next/navigation'
import { useRef, useState, useTransition } from 'react'
import { receiveOvertimeAction, retryOvertimeInvoiceAction } from '@/features/finance'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { type Bank, vietQrUrl } from '../domain/receipt'
import { COUNTER_KEY, COUNTERS, PAYMENTS, type Payment } from '../domain/sale'
import type { OvertimeDone, OvertimeDue, OvertimeRate } from '../domain/types'

type Counter = (typeof COUNTERS)[number]['value']
const slipUrl = (code: string) => `/in/ve/${encodeURIComponent(code)}?mode=bugio&print=1`
const POPUP = 'width=420,height=700'
const missingInvoice = (d: OvertimeDone) => !d.invoiceNo && !d.inTicketInvoice

/**
 * Ô "BÙ GIỜ" dưới các gói vé (chủ chốt 25/12/2026): lái xe trả khách trễ giờ là ô chuyển đỏ, quầy bấm vào để thu.
 * Quầy chỉ chọn cách khách trả; số phút và số tiền do máy chủ chốt, quầy không sửa / miễn được.
 */
export function OvertimeCollectPanel({
  due,
  done: collected,
  rates,
  bank,
}: {
  due: OvertimeDue[]
  done: OvertimeDone[]
  rates: OvertimeRate[]
  bank: Bank | null
}) {
  const done = collected.filter((d) => d.todayTrip)
  const old = collected.filter((d) => !d.todayTrip)
  const toast = useToast()
  const router = useRouter()
  const [pending, start] = useTransition()
  const [open, setOpen] = useState(false)
  const [target, setTarget] = useState<OvertimeDue | null>(null)
  const [method, setMethod] = useState<Payment>('Tiền mặt')
  const [counter, setCounter] = useState<Counter>(COUNTERS[0].value)
  const busy = useRef(false)

  const total = due.reduce((s, r) => s + r.amount, 0)
  const noInvoice = done.filter(missingInvoice).length

  function close() {
    setOpen(false)
    setTarget(null)
  }

  function pick(r: OvertimeDue) {
    const saved = localStorage.getItem(COUNTER_KEY)
    setCounter(COUNTERS.find((c) => c.value === saved)?.value ?? COUNTERS[0].value)
    setMethod('Tiền mặt')
    setTarget(r)
  }

  function collect() {
    if (!target || busy.current) return
    busy.current = true
    const code = target.code
    // Mở sẵn cửa sổ in ngay lúc bấm (trình duyệt chặn nếu mở sau khi chờ máy chủ); lưu xong mới nạp vé
    const win = window.open('', '_blank', POPUP)
    if (win) win.document.write('<p style="font:16px sans-serif;padding:16px">Đang lưu vé bù giờ…</p>')
    start(async () => {
      try {
        const res = await safeAction(receiveOvertimeAction({ code, method, counter }))
        if (!res.ok) {
          win?.close()
          toast(res.error, 'error')
          return
        }
        setTarget(null)
        const inv = res.data.invoice
        toast(
          inv.status === 'da_phat_hanh'
            ? `Đã thu bù giờ ${code}, hóa đơn số ${inv.invoiceNo}`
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

  return (
    <div data-no-sell-key className="mt-2">
      <button
        type="button"
        onClick={() => setOpen(true)}
        className={`w-full p-3 rounded-xl border-2 text-left flex items-center gap-3 ${hot ? 'border-rose-600 bg-rose-50 ring-2 ring-rose-300' : 'border-amber-400 bg-amber-50 hover:border-amber-600'}`}
      >
        <span className="text-2xl" aria-hidden="true">
          ⏱️
        </span>
        <span className="flex-1 min-w-0">
          <span className="block text-sm font-extrabold text-slate-900">BÙ GIỜ (khách trễ giờ)</span>
          <span className={`block text-xs font-bold ${hot ? 'text-rose-700' : 'text-slate-600'}`}>
            {hot ? `${due.length} xe cần thu · ${formatVnd(total)}` : 'Chưa có xe nào cần thu'}
          </span>
          {noInvoice > 0 && (
            <span className="block text-xs font-bold text-rose-700">⚠️ {noInvoice} khoản chưa có hóa đơn</span>
          )}
        </span>
        <span
          className={`px-3 py-2 rounded-lg text-xs font-extrabold whitespace-nowrap ${hot ? 'bg-rose-600 text-white' : 'bg-white border border-amber-400 text-amber-900'}`}
        >
          {hot ? 'BẤM ĐỂ THU' : 'XEM'}
        </span>
      </button>

      <Modal
        open={open}
        onClose={close}
        title={target ? `Thu bù giờ · ${target.code}` : '⏱️ Bù giờ hôm nay'}
        size="max-w-md"
      >
        {target ? (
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
            <button
              type="button"
              disabled={pending}
              onClick={collect}
              className="w-full py-4 rounded-xl bg-emerald-600 text-white text-base font-extrabold disabled:opacity-60"
            >
              {pending ? 'ĐANG LƯU…' : '✅ ĐÃ THU TIỀN & IN VÉ BÙ GIỜ'}
            </button>
            <button
              type="button"
              disabled={pending}
              onClick={() => setTarget(null)}
              className="w-full py-2 text-xs font-bold text-slate-600 underline"
            >
              Quay lại danh sách
            </button>
          </div>
        ) : (
          <div className="space-y-3 text-sm">
            <div>
              <div className="text-xs font-bold text-slate-500 mb-1.5">CẦN THU ({due.length})</div>
              {due.length === 0 && (
                <p className="p-3 rounded-xl bg-slate-50 text-xs text-slate-600">
                  Chưa có xe nào. Lái xe bấm trả khách mà khách trễ giờ thì xe đó tự hiện ở đây.
                </p>
              )}
              <div className="space-y-2">
                {due.map((r) => (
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
                      <span className="text-xs font-bold text-amber-800">Chờ duyệt miễn</span>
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
            {done.length > 0 && (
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
            {old.length > 0 && (
              <p className="p-2 rounded-lg bg-slate-50 text-[11px] text-slate-600">
                Ngoài ra có {old.length} khoản của chuyến ngày trước, hôm nay mới ghi nhận (
                {formatVnd(old.reduce((s, d) => s + d.amount, 0))}). Kế toán xử lý, quầy không cần bấm gì.
              </p>
            )}
            {rates.length > 0 && (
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
                    Trễ tới {rates[0].fromMin - 1} phút không thu. Quầy không được miễn, khách xin miễn thì
                    gọi điều hành.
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
