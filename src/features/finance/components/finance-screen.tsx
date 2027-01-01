'use client'

import { useRouter } from 'next/navigation'
import { useMemo, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import {
  deleteExpenseAction,
  reconcileDayAction,
  reconcileOrderAction,
  saveExpenseAction,
  settleRefundAction,
} from '../actions'
import {
  blockReason,
  CATEGORIES,
  canReconcile,
  type DraftItem,
  EXPENSE_METHODS,
  type ExpenseRow,
  type FinanceDay,
  itemsTotal,
  METHOD_FILTERS,
  matchRow,
  STATE_FILTERS,
  toNumber,
  toQty,
} from '../domain/finance'
import { OvertimePending } from './overtime-pending'
import { ShiftClosing } from './shift-closing'

type Props = {
  data: FinanceDay
  canReconcile: boolean
  /** Giám đốc / kế toán: đối soát được đơn của người khác */
  canReconcileAll: boolean
  canCreateExpense: boolean
  canEditExpense: boolean
  canDeleteExpense: boolean
  canClose: boolean
  canReopen: boolean
}

const field = 'w-full px-3 py-2 rounded-lg border border-slate-300 text-sm bg-white'
const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const gold = 'px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient'

type ExpenseForm = {
  code: string
  title: string
  category: string
  receiver: string
  phone: string
  car: string
  method: string
  note: string
  items: DraftItem[]
}
const blankItem: DraftItem = { name: '', qty: '1', unit: '', price: '' }
const blankForm: ExpenseForm = {
  code: '',
  title: '',
  category: CATEGORIES[0],
  receiver: '',
  phone: '',
  car: '',
  method: 'Tiền mặt',
  note: '',
  items: [{ ...blankItem }],
}

function Card({ label, value, sub, tone }: { label: string; value: string; sub?: string; tone?: string }) {
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <p className="text-[11px] font-semibold text-slate-500 uppercase">{label}</p>
      <p className={`text-xl font-extrabold ${tone ?? 'text-slate-900'}`}>{value}</p>
      {sub && <p className="text-[11px] text-slate-500">{sub}</p>}
    </div>
  )
}

/** Đối soát tiền & phiếu chi (M09). Mọi số tiền do máy chủ tính; màn này chỉ hiển thị và gửi lựa chọn. */
export function FinanceScreen({
  data,
  canReconcile: mayReconcile,
  canReconcileAll,
  canCreateExpense,
  canEditExpense,
  canDeleteExpense,
  canClose,
  canReopen,
}: Props) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [method, setMethod] = useState('ALL')
  const [state, setState] = useState('ALL')
  const [form, setForm] = useState<ExpenseForm | null>(null)
  const [deleting, setDeleting] = useState<ExpenseRow | null>(null)
  const [reason, setReason] = useState('')
  const [settling, setSettling] = useState<{ id: number; order: string; amount: number } | null>(null)
  const [settleMethod, setSettleMethod] = useState('Tiền mặt')

  const t = data.totals
  const rows = useMemo(
    () => data.orders.filter((o) => matchRow(o, method, state)),
    [data.orders, method, state],
  )
  const pendingRefunds = data.refunds.filter((r) => !r.settled)
  const draftTotal = form
    ? itemsTotal(form.items.map((i) => ({ qty: toQty(i.qty), price: toNumber(i.price) })))
    : 0

  const run = <T,>(
    p: Promise<{ ok: true; data: T } | { ok: false; error: string }>,
    okMsg: (d: T) => string,
    after?: () => void,
  ) =>
    start(async () => {
      const res = await safeAction(p)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(okMsg(res.data), 'success')
      after?.()
    })

  function saveExpense() {
    if (!form) return
    const f = form
    run(
      saveExpenseAction({
        ...(f.code ? { code: f.code } : {}),
        title: f.title,
        category: f.category,
        receiver: f.receiver,
        phone: f.phone,
        car: f.car,
        method: f.method,
        note: f.note,
        items: f.items.map((i) => ({
          name: i.name,
          qty: toQty(i.qty),
          unit: i.unit,
          price: toNumber(i.price),
        })),
      }),
      (d) => `Đã lưu phiếu chi ${d.code} — ${formatVnd(d.total)}`,
      () => {
        setForm(null)
        if (!f.code) return
      },
    )
  }

  function openEdit(e: ExpenseRow) {
    setForm({
      code: e.code,
      title: e.title,
      category: e.category || CATEGORIES[0],
      receiver: e.receiver,
      phone: e.receiverPhone,
      car: e.car,
      method: e.method,
      note: e.note,
      items: e.items.map((i) => ({ name: i.name, qty: String(i.qty), unit: i.unit, price: String(i.price) })),
    })
  }

  const setItem = (idx: number, patch: Partial<DraftItem>) =>
    setForm((f) => (f ? { ...f, items: f.items.map((it, i) => (i === idx ? { ...it, ...patch } : it)) } : f))

  return (
    <div className="space-y-6">
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-sm font-bold text-slate-900">Đối soát tiền & phiếu chi</h3>
          <p className="text-xs text-slate-500">Số liệu theo ngày giờ Việt Nam, máy chủ tính</p>
        </div>
        <div className="flex items-center gap-2 flex-wrap">
          <input
            type="date"
            aria-label="Chọn ngày"
            value={data.day}
            onChange={(e) => e.target.value && router.push(`/doi-soat?day=${e.target.value}`)}
            className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
          />
          {canCreateExpense && (
            <button
              type="button"
              onClick={() => setForm({ ...blankForm, items: [{ ...blankItem }] })}
              className={gold}
            >
              🧾 Lập phiếu chi vận hành
            </button>
          )}
        </div>
      </div>

      <div className={`grid grid-cols-2 gap-3 ${canReconcileAll ? 'lg:grid-cols-4' : 'lg:grid-cols-3'}`}>
        <Card
          label="Tổng thu"
          value={formatVnd(t.revenue)}
          sub={`Đã đối soát ${formatVnd(t.reconciled)}`}
          tone="text-emerald-700"
        />
        <Card label="Chờ đối soát" value={formatVnd(t.pending)} tone="text-amber-700" />
        {/* Quầy vé (chỉ đối soát đơn của mình) không thấy chi phí và hoa hồng — chủ chốt 19/12/2026 */}
        {canReconcileAll && (
          <Card
            label="Chi phí vận hành & hoa hồng CTV"
            value={formatVnd(t.expenses + t.commission)}
            sub={`Chi ${formatVnd(t.expenses)} · Hoa hồng ${formatVnd(t.commission)}`}
            tone="text-rose-700"
          />
        )}
        <Card
          label="Lợi nhuận gộp"
          value={formatVnd(t.gross)}
          sub={t.margin === null ? '' : `Biên ${t.margin}%`}
          tone={t.gross < 0 ? 'text-rose-700' : 'text-imperial-900'}
        />
      </div>

      <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
        <div className="p-4 flex flex-wrap items-center justify-between gap-2 border-b border-slate-100">
          <h4 className="text-sm font-bold">Giao dịch trong ngày ({rows.length})</h4>
          <div className="flex items-center gap-2 flex-wrap">
            <select
              aria-label="Lọc cách trả"
              value={method}
              onChange={(e) => setMethod(e.target.value)}
              className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
            >
              {METHOD_FILTERS.map((m) => (
                <option key={m.value} value={m.value}>
                  {m.label}
                </option>
              ))}
            </select>
            <select
              aria-label="Lọc trạng thái đối soát"
              value={state}
              onChange={(e) => setState(e.target.value)}
              className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
            >
              {STATE_FILTERS.map((m) => (
                <option key={m.value} value={m.value}>
                  {m.label}
                </option>
              ))}
            </select>
            {mayReconcile && (
              <button
                type="button"
                disabled={pending}
                onClick={() =>
                  run(
                    reconcileDayAction({ day: data.day }),
                    (d) =>
                      `Đã đối soát ${d.done} đơn${d.skipped ? `, bỏ qua ${d.skipped} đơn chưa đủ điều kiện` : ''}`,
                  )
                }
                className={gold}
              >
                Đối soát tất cả khoản chờ
              </button>
            )}
          </div>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-xs">
            <thead className="bg-slate-50 text-slate-500">
              <tr>
                <th className="text-left p-2">Giờ</th>
                <th className="text-left p-2">Mã đơn</th>
                <th className="text-left p-2">Gói</th>
                <th className="text-left p-2">Cách trả</th>
                <th className="text-right p-2">Số tiền</th>
                <th className="text-left p-2">Trạng thái</th>
                <th className="p-2" />
              </tr>
            </thead>
            <tbody>
              {rows.length === 0 && (
                <tr>
                  <td colSpan={7} className="p-4 text-center text-slate-500">
                    Không có giao dịch phù hợp
                  </td>
                </tr>
              )}
              {rows.map((o) => (
                <tr key={o.code} className="border-t border-slate-100">
                  <td className="p-2 whitespace-nowrap">{formatDateTime(o.createdAt)}</td>
                  <td className="p-2 font-mono">{o.code}</td>
                  <td className="p-2">{o.routeName}</td>
                  <td className="p-2">{o.method}</td>
                  <td className="p-2 text-right font-semibold">
                    {formatVnd(o.amount)}
                    {o.overtime > 0 && (
                      <span className="block whitespace-nowrap text-[11px] font-normal text-slate-500">
                        vé {formatVnd(o.amount - o.overtime)} + bù giờ {formatVnd(o.overtime)}
                      </span>
                    )}
                  </td>
                  <td className="p-2">
                    {o.reconciled ? (
                      <span className="inline-flex items-center gap-1 rounded-full bg-emerald-100 px-3 py-1 text-xs font-bold text-emerald-800 ring-1 ring-emerald-300">
                        ✓ Đã đối soát
                      </span>
                    ) : blockReason(o) ? (
                      <span className="inline-flex items-center rounded-full bg-rose-100 px-3 py-1 text-xs font-bold text-rose-800 ring-1 ring-rose-300">
                        {blockReason(o)}
                      </span>
                    ) : (
                      <span className="inline-flex items-center gap-1 rounded-full bg-amber-100 px-3 py-1 text-xs font-bold text-amber-800 ring-1 ring-amber-300">
                        ⏳ Chờ đối soát
                      </span>
                    )}
                  </td>
                  <td className="p-2 text-right">
                    {mayReconcile && (canReconcileAll || o.mine) && canReconcile(o) && (
                      <button
                        type="button"
                        disabled={pending}
                        className="rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-bold text-white shadow-sm hover:bg-emerald-700 disabled:opacity-60"
                        onClick={() => run(reconcileOrderAction(o.code), () => `Đã xác nhận khớp ${o.code}`)}
                      >
                        Xác nhận khớp
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
        <h4 className="p-4 text-sm font-bold border-b border-slate-100">
          Phiếu chi vận hành ({data.expenses.length})
        </h4>
        <div className="overflow-x-auto">
          <table className="w-full text-xs">
            <tbody>
              {data.expenses.length === 0 && (
                <tr>
                  <td className="p-4 text-center text-slate-500">Chưa có phiếu chi</td>
                </tr>
              )}
              {data.expenses.map((e) => (
                <tr key={e.code} className="border-t border-slate-100">
                  <td className="p-2 whitespace-nowrap">{formatDateTime(e.at)}</td>
                  <td className="p-2 font-mono">{e.code}</td>
                  <td className="p-2">
                    {e.title}
                    <span className="block text-slate-500">
                      {e.category} · {e.receiver}
                    </span>
                  </td>
                  <td className="p-2">{e.method}</td>
                  <td className="p-2 text-right font-semibold text-rose-700">{formatVnd(e.total)}</td>
                  <td className="p-2 text-right whitespace-nowrap space-x-1">
                    <a
                      href={`/in/phieu-chi/${encodeURIComponent(e.code)}?print=1`}
                      target="_blank"
                      rel="noreferrer"
                      className={btn}
                    >
                      In
                    </a>
                    {canEditExpense && (
                      <button type="button" className={btn} onClick={() => openEdit(e)}>
                        Sửa
                      </button>
                    )}
                    {canDeleteExpense && (
                      <button
                        type="button"
                        className={`${btn} text-rose-700`}
                        onClick={() => {
                          setDeleting(e)
                          setReason('')
                        }}
                      >
                        Xoá
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      {data.refunds.length > 0 && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
          <h4 className="p-4 text-sm font-bold border-b border-slate-100">
            Hoàn tiền cho khách ({pendingRefunds.length} khoản chờ chi trả)
          </h4>
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <tbody>
                {data.refunds.map((r) => (
                  <tr key={r.id} className="border-t border-slate-100">
                    <td className="p-2 whitespace-nowrap">{formatDateTime(r.at)}</td>
                    <td className="p-2 font-mono">{r.order}</td>
                    <td className="p-2">{r.reason}</td>
                    <td className="p-2 text-right font-semibold">{formatVnd(r.amount)}</td>
                    <td className="p-2 text-right">
                      {r.settled ? (
                        <span className="text-emerald-700">Đã hoàn ({r.settledMethod})</span>
                      ) : (
                        canClose && (
                          <button
                            type="button"
                            className={gold}
                            onClick={() => {
                              setSettling({ id: r.id, order: r.order, amount: r.amount })
                              setSettleMethod('Tiền mặt')
                            }}
                          >
                            Đã hoàn
                          </button>
                        )
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      )}

      <OvertimePending rows={data.overtimePending} canReceive={canClose} />

      <ShiftClosing data={data} canClose={canClose} canReopen={canReopen} />

      <Modal
        open={form !== null}
        onClose={() => setForm(null)}
        title={form?.code ? `Sửa phiếu chi ${form.code}` : '🧾 Lập phiếu chi vận hành'}
        size="max-w-2xl"
      >
        {form && (
          <div className="space-y-3">
            <input
              className={field}
              placeholder="Nội dung chi"
              value={form.title}
              onChange={(e) => setForm({ ...form, title: e.target.value })}
            />
            <div className="grid grid-cols-2 gap-2">
              <select
                aria-label="Loại chi"
                className={field}
                value={form.category}
                onChange={(e) => setForm({ ...form, category: e.target.value })}
              >
                {CATEGORIES.map((c) => (
                  <option key={c}>{c}</option>
                ))}
              </select>
              <select
                aria-label="Cách chi"
                className={field}
                value={form.method}
                onChange={(e) => setForm({ ...form, method: e.target.value })}
              >
                {EXPENSE_METHODS.map((c) => (
                  <option key={c}>{c}</option>
                ))}
              </select>
              <input
                className={field}
                placeholder="Người nhận tiền (bắt buộc)"
                value={form.receiver}
                onChange={(e) => setForm({ ...form, receiver: e.target.value })}
              />
              <input
                className={field}
                placeholder="SĐT người nhận"
                inputMode="tel"
                value={form.phone}
                onChange={(e) => setForm({ ...form, phone: e.target.value })}
              />
              <input
                className={field}
                placeholder="Xe liên quan (nếu có)"
                value={form.car}
                onChange={(e) => setForm({ ...form, car: e.target.value })}
              />
              <input
                className={field}
                placeholder="Ghi chú"
                value={form.note}
                onChange={(e) => setForm({ ...form, note: e.target.value })}
              />
            </div>
            <div className="space-y-2">
              {form.items.map((it, idx) => (
                // biome-ignore lint/suspicious/noArrayIndexKey: dòng nháp chưa có id
                <div key={idx} className="grid grid-cols-[1fr_4rem_4rem_6rem_2rem] gap-1">
                  <input
                    className={field}
                    placeholder="Tên món"
                    value={it.name}
                    onChange={(e) => setItem(idx, { name: e.target.value })}
                  />
                  <input
                    className={field}
                    placeholder="SL"
                    inputMode="decimal"
                    value={it.qty}
                    onChange={(e) => setItem(idx, { qty: e.target.value })}
                  />
                  <input
                    className={field}
                    placeholder="ĐVT"
                    value={it.unit}
                    onChange={(e) => setItem(idx, { unit: e.target.value })}
                  />
                  <input
                    className={field}
                    placeholder="Đơn giá"
                    inputMode="numeric"
                    value={it.price}
                    onChange={(e) => setItem(idx, { price: e.target.value })}
                  />
                  <button
                    type="button"
                    aria-label="Bỏ dòng"
                    className="text-rose-600 font-bold"
                    disabled={form.items.length === 1}
                    onClick={() => setForm({ ...form, items: form.items.filter((_, i) => i !== idx) })}
                  >
                    ×
                  </button>
                </div>
              ))}
              <button
                type="button"
                className={btn}
                onClick={() => setForm({ ...form, items: [...form.items, { ...blankItem }] })}
              >
                + Thêm món
              </button>
            </div>
            <p className="text-sm font-bold text-right">
              Tạm tính: {formatVnd(draftTotal)}{' '}
              <span className="text-[11px] font-normal text-slate-500">(máy chủ tính lại khi lưu)</span>
            </p>
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setForm(null)}>
                Hủy
              </button>
              <button type="button" className={gold} disabled={pending} onClick={saveExpense}>
                {pending ? 'Đang lưu…' : 'Lưu phiếu chi'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal
        open={deleting !== null}
        onClose={() => setDeleting(null)}
        title={`Xoá phiếu chi ${deleting?.code ?? ''}`}
      >
        <div className="space-y-3">
          <p className="text-xs text-slate-600">Phiếu chỉ bị ẩn (xoá mềm), vẫn lưu lịch sử. Ghi lý do:</p>
          <textarea className={field} rows={3} value={reason} onChange={(e) => setReason(e.target.value)} />
          <div className="flex justify-end gap-2">
            <button type="button" className={btn} onClick={() => setDeleting(null)}>
              Hủy
            </button>
            <button
              type="button"
              className={gold}
              disabled={pending}
              onClick={() =>
                deleting &&
                run(
                  deleteExpenseAction({ code: deleting.code, reason }),
                  () => `Đã xoá phiếu ${deleting.code}`,
                  () => setDeleting(null),
                )
              }
            >
              Xoá phiếu
            </button>
          </div>
        </div>
      </Modal>

      <Modal
        open={settling !== null}
        onClose={() => setSettling(null)}
        title="Xác nhận đã hoàn tiền cho khách"
      >
        {settling && (
          <div className="space-y-3">
            <p className="text-sm">
              Đơn <b>{settling.order}</b> — hoàn <b>{formatVnd(settling.amount)}</b>
            </p>
            <select
              aria-label="Cách hoàn"
              className={field}
              value={settleMethod}
              onChange={(e) => setSettleMethod(e.target.value)}
            >
              <option>Tiền mặt</option>
              <option>Chuyển khoản QR</option>
            </select>
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setSettling(null)}>
                Hủy
              </button>
              <button
                type="button"
                className={gold}
                disabled={pending}
                onClick={() =>
                  run(
                    settleRefundAction({ id: settling.id, method: settleMethod }),
                    (d) => `Đã hoàn ${formatVnd(d.amount)} cho đơn ${d.order}`,
                    () => setSettling(null),
                  )
                }
              >
                Đã hoàn
              </button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
