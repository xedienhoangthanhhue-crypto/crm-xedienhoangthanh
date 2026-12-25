'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDate, formatDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { closeShiftAction, reopenShiftAction } from '../actions'
import { type ClosingRow, COUNTERS, type FinanceDay, toNumber } from '../domain/finance'
import { type CounterExpected, gap, moneyInput } from '../domain/shift'

const field = 'w-full px-3 py-2 rounded-lg border border-slate-300 text-sm bg-white'
const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const gold = 'px-4 py-2 rounded-lg text-xs font-bold text-imperial-900 gold-gradient disabled:opacity-50'

function GapLine({ counted, expected }: { counted: number; expected: number }) {
  const g = gap(counted, expected)
  if (g.kind === 'match') return <p className="text-sm font-bold text-emerald-700">✅ Khớp</p>
  return (
    <p className="text-sm font-bold text-rose-700">
      ⚠️ {g.kind === 'short' ? 'THIẾU' : 'THỪA'} {formatVnd(g.amount)}
    </p>
  )
}

/** Số "theo máy" của một loại tiền, kèm giải thích phần tiền còn nợ khách. */
function ExpectedLine({
  label,
  total,
  orders,
  sales,
  refund,
  overtime,
}: {
  label: string
  total: number
  orders: number
  sales: number
  refund: number
  overtime: number
}) {
  return (
    <div>
      <div className="flex items-baseline justify-between gap-2">
        <span>
          {label} <span className="text-slate-500">({orders} đơn)</span>
        </span>
        <b className="text-sm">{formatVnd(total)}</b>
      </div>
      {refund > 0 && (
        <p className="text-[11px] text-amber-700">
          Gồm {formatVnd(sales)} tiền vé và {formatVnd(refund)} chưa hoàn cho khách (tiền còn đang giữ).
        </p>
      )}
      {overtime > 0 && (
        <p className="text-[11px] text-slate-600">Đã gồm {formatVnd(overtime)} tiền bù giờ quầy thu.</p>
      )}
    </div>
  )
}

function ClosedBox({ cl, now }: { cl: ClosingRow; now: CounterExpected | undefined }) {
  const rows = [
    { label: 'Tiền mặt', expected: cl.expectedCash, counted: cl.countedCash },
    { label: 'Chuyển khoản', expected: cl.expectedTransfer, counted: cl.countedTransfer },
  ]
  const changed = now && (now.cash !== cl.expectedCash || now.transfer !== cl.expectedTransfer)
  return (
    <div className="space-y-2">
      <p className="text-emerald-700 font-semibold">
        🔒 Đã chốt {formatDateTime(cl.at)} · {cl.by} · {cl.orders} đơn
      </p>
      <table className="w-full">
        <thead className="text-slate-500">
          <tr>
            <th className="text-left font-semibold py-1" />
            <th className="text-right font-semibold">Theo máy</th>
            <th className="text-right font-semibold">Đếm được</th>
            <th className="text-right font-semibold">Kết quả</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => {
            const g = gap(r.counted, r.expected)
            return (
              <tr key={r.label} className="border-t border-slate-100">
                <td className="py-1">{r.label}</td>
                <td className="text-right">{formatVnd(r.expected)}</td>
                <td className="text-right">{formatVnd(r.counted)}</td>
                <td
                  className={`text-right font-bold ${g.kind === 'match' ? 'text-emerald-700' : 'text-rose-700'}`}
                >
                  {g.kind === 'match'
                    ? 'Khớp'
                    : `${g.kind === 'short' ? 'Thiếu' : 'Thừa'} ${formatVnd(g.amount)}`}
                </td>
              </tr>
            )
          })}
        </tbody>
      </table>
      {cl.note && <p className="text-slate-600">Lý do / ghi chú: {cl.note}</p>}
      {changed && (
        <p className="rounded-lg bg-amber-50 border border-amber-200 p-2 text-amber-800">
          Sau khi chốt, số theo máy đã đổi (bán thêm vé, thu bù giờ hoặc hoàn tiền): tiền mặt nay là{' '}
          <b>{formatVnd(now.cash)}</b>, chuyển khoản <b>{formatVnd(now.transfer)}</b>. Báo kế toán xem lại.
        </p>
      )}
    </div>
  )
}

/** Chốt ca cuối ngày theo quầy. Máy chủ tính số theo máy và kiểm lại khi chốt. */
export function ShiftClosing({
  data,
  canClose,
  canReopen,
}: {
  data: FinanceDay
  canClose: boolean
  canReopen: boolean
}) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [closing, setClosing] = useState<string | null>(null)
  const [cash, setCash] = useState('')
  const [transfer, setTransfer] = useState('')
  const [note, setNote] = useState('')
  const [reopen, setReopen] = useState<number | null>(null)
  const [reason, setReason] = useState('')

  const preview = (c: string) => data.shift?.counters.find((x) => x.counter === c)
  const exp = closing ? preview(closing) : undefined
  const filled = cash !== '' && transfer !== ''
  const mismatch = !!exp && filled && (toNumber(cash) !== exp.cash || toNumber(transfer) !== exp.transfer)
  const needNote = mismatch && note.trim().length < 3
  const { wavePending, roadCash, running } = data.blockers

  function open(counter: string) {
    setClosing(counter)
    setCash('')
    setTransfer('')
    setNote('')
  }

  function submit() {
    if (!closing) return
    const counter = closing
    start(async () => {
      const res = await safeAction(
        closeShiftAction({
          counter,
          day: data.day,
          cash: toNumber(cash),
          transfer: toNumber(transfer),
          note,
        }),
      )
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      const d = res.data
      toast(
        d.diffCash === 0 && d.diffTransfer === 0
          ? `Đã chốt ca ${counter}: tiền khớp`
          : `Đã chốt ca ${counter}: có lệch, đã ghi lý do`,
        'success',
      )
      setClosing(null)
    })
  }

  function submitReopen() {
    if (reopen === null) return
    start(async () => {
      const res = await safeAction(reopenShiftAction({ id: reopen, reason }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast('Đã mở lại ca', 'success')
      setReopen(null)
    })
  }

  return (
    <section className="bg-white rounded-xl border border-slate-200 shadow-xs p-4 space-y-3">
      <div>
        <h4 className="text-sm font-bold">Chốt ca ngày {formatDate(data.day)}</h4>
        <p className="text-xs text-slate-500">Cuối ngày mỗi quầy chốt một lần.</p>
      </div>

      <ol className="grid sm:grid-cols-3 gap-2 text-xs">
        <li className="rounded-lg bg-slate-50 p-3">
          <b>1. Trước khi đếm</b>
          <br />
          Bán xong vé trong ngày, chờ xe về hết, khách hủy vé thì trả tiền rồi bấm “Đã hoàn”.
        </li>
        <li className="rounded-lg bg-slate-50 p-3">
          <b>2. Đếm tiền</b>
          <br />
          Đếm tiền mặt bán vé và bù giờ trong ngăn kéo (không tính tiền lẻ để sẵn đầu ngày). Xem sao kê ngân
          hàng để cộng tiền khách chuyển khoản.
        </li>
        <li className="rounded-lg bg-slate-50 p-3">
          <b>3. Chốt ca</b>
          <br />
          Nhập hai số đã đếm. Khớp thì bấm chốt. Thiếu hoặc thừa thì đếm lại, vẫn lệch thì ghi lý do. Chốt
          xong không hủy / đổi vé của ca đó.
        </li>
      </ol>

      {(wavePending > 0 || roadCash > 0 || running > 0) && (
        <ul className="text-xs rounded-lg border border-amber-200 bg-amber-50 p-3 space-y-1 text-amber-800">
          {wavePending > 0 && (
            <li>
              ⛔ <b>{wavePending} chuyến chờ duyệt miễn bù giờ</b> — duyệt xong mới chốt được.
            </li>
          )}
          {roadCash > 0 && (
            <li>
              ⛔ <b>{roadCash} đơn lái xe chưa nộp tiền mặt</b> — thu tiền của lái xe xong mới chốt được.
            </li>
          )}
          {running > 0 && (
            <li>
              ⏳ <b>{running} đơn đang chạy</b> — nên chờ xe về, vì khách đi quá giờ sẽ phát sinh tiền bù giờ.
            </li>
          )}
        </ul>
      )}

      <div className="grid lg:grid-cols-2 gap-3">
        {COUNTERS.map((c) => {
          const cl = data.closings.find((x) => x.counter === c && !x.reopened)
          const e = preview(c)
          return (
            <div key={c} className="rounded-lg border border-slate-200 p-3 text-xs space-y-2">
              <p className="font-bold text-sm">{c}</p>
              {cl ? (
                <>
                  <ClosedBox cl={cl} now={e} />
                  {canReopen && (
                    <button
                      type="button"
                      className={btn}
                      onClick={() => {
                        setReopen(cl.id)
                        setReason('')
                      }}
                    >
                      Mở lại ca
                    </button>
                  )}
                </>
              ) : e ? (
                <>
                  <p className="text-slate-500">Theo máy, quầy phải có:</p>
                  <ExpectedLine
                    label="Tiền mặt"
                    total={e.cash}
                    orders={e.cashOrders}
                    sales={e.cashSales}
                    refund={e.cashRefund}
                    overtime={e.overtimeCash}
                  />
                  <ExpectedLine
                    label="Chuyển khoản"
                    total={e.transfer}
                    orders={e.transferOrders}
                    sales={e.transferSales}
                    refund={e.transferRefund}
                    overtime={e.overtimeTransfer}
                  />
                  {canClose && (
                    <button type="button" className={gold} onClick={() => open(c)}>
                      Đếm tiền & chốt ca
                    </button>
                  )}
                </>
              ) : (
                <p className="text-rose-700">Không tải được số theo máy, tải lại trang.</p>
              )}
            </div>
          )
        })}
      </div>

      {data.shift && data.shift.roadCash > 0 && (
        <p className="text-xs text-slate-600">
          Ngoài hai quầy: lái xe đã thu tiền mặt dọc đường <b>{formatVnd(data.shift.roadCash)}</b>. Khoản này
          không tính vào ca của quầy nào, kế toán thu riêng.
        </p>
      )}

      <Modal
        open={closing !== null}
        onClose={() => setClosing(null)}
        title={`Chốt ca — ${closing ?? ''}`}
        subtitle={`Ngày ${formatDate(data.day)}`}
      >
        {exp && (
          <div className="space-y-4">
            {(
              [
                ['cash', 'Tiền mặt', 'Đếm được trong ngăn kéo', cash, setCash, exp.cash],
                [
                  'transfer',
                  'Chuyển khoản',
                  'Khách đã chuyển (xem sao kê)',
                  transfer,
                  setTransfer,
                  exp.transfer,
                ],
              ] as const
            ).map(([key, title, label, value, set, expected]) => (
              <div key={key} className="rounded-lg border border-slate-200 p-3 space-y-2">
                <div className="flex justify-between gap-2 text-sm">
                  <b>{title}</b>
                  <span>
                    Theo máy: <b>{formatVnd(expected)}</b>
                  </span>
                </div>
                <label className="block text-xs text-slate-600" htmlFor={`close-${key}`}>
                  {label} (đ) — không có thì gõ 0
                </label>
                <input
                  id={`close-${key}`}
                  className={`${field} text-right text-lg font-bold`}
                  inputMode="numeric"
                  autoComplete="off"
                  value={value}
                  onChange={(e) => set(moneyInput(e.target.value))}
                />
                {value !== '' && <GapLine counted={toNumber(value)} expected={expected} />}
              </div>
            ))}
            <div className="space-y-1">
              <label className="block text-xs text-slate-600" htmlFor="close-note">
                {mismatch ? 'Lý do lệch (bắt buộc)' : 'Ghi chú (không bắt buộc)'}
              </label>
              <textarea
                id="close-note"
                className={field}
                rows={2}
                maxLength={300}
                placeholder={mismatch ? 'Ví dụ: chi 50.000đ mua nước từ ngăn kéo' : ''}
                value={note}
                onChange={(e) => setNote(e.target.value)}
              />
            </div>
            {(!filled || needNote) && (
              <p className="text-xs text-amber-700">
                {filled ? 'Tiền đang lệch: ghi lý do rồi mới chốt được.' : 'Nhập đủ hai số tiền để chốt.'}
              </p>
            )}
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setClosing(null)}>
                Hủy
              </button>
              <button
                type="button"
                className={gold}
                disabled={pending || !filled || needNote}
                onClick={submit}
              >
                {pending ? 'Đang chốt…' : mismatch ? 'Chốt ca (có lệch)' : 'Chốt ca'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={reopen !== null} onClose={() => setReopen(null)} title="Mở lại ca đã chốt">
        <div className="space-y-3">
          <p className="text-xs text-slate-600">Thao tác nhạy cảm: phải ghi lý do, được lưu vào nhật ký.</p>
          <textarea
            className={field}
            aria-label="Lý do mở lại ca"
            rows={3}
            value={reason}
            onChange={(e) => setReason(e.target.value)}
          />
          <div className="flex justify-end gap-2">
            <button type="button" className={btn} onClick={() => setReopen(null)}>
              Hủy
            </button>
            <button type="button" className={gold} disabled={pending} onClick={submitReopen}>
              Mở lại ca
            </button>
          </div>
        </div>
      </Modal>
    </section>
  )
}
