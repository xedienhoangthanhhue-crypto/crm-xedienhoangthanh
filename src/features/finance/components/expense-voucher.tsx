'use client'

import { useEffect } from 'react'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import type { ExpenseRow } from '../domain/finance'

/** Phiếu chi in khổ A5: chỉ in sau khi máy chủ đã lưu (AGENTS 20). */
export function ExpenseVoucher({ expense, autoPrint }: { expense: ExpenseRow; autoPrint: boolean }) {
  useEffect(() => {
    if (!autoPrint) return
    const t = setTimeout(() => window.print(), 300)
    return () => clearTimeout(t)
  }, [autoPrint])
  return (
    <div className="mx-auto max-w-xl bg-white p-6 text-sm text-slate-900">
      <h1 className="text-center text-lg font-extrabold">PHIẾU CHI</h1>
      <p className="text-center text-xs">
        Xe Điện Hoàng Thành · Mã {expense.code} · {formatTimeDate(expense.at)}
      </p>
      <div className="mt-3 space-y-1">
        <p>
          <b>Nội dung:</b> {expense.title} ({expense.category})
        </p>
        <p>
          <b>Người nhận:</b> {expense.receiver} {expense.receiverPhone && `· ${expense.receiverPhone}`}
        </p>
        {expense.car && (
          <p>
            <b>Xe:</b> {expense.car}
          </p>
        )}
        <p>
          <b>Cách chi:</b> {expense.method}
        </p>
      </div>
      <table className="mt-3 w-full text-xs">
        <thead>
          <tr className="border-b">
            <th className="text-left">Món</th>
            <th>SL</th>
            <th>ĐVT</th>
            <th className="text-right">Đơn giá</th>
            <th className="text-right">Thành tiền</th>
          </tr>
        </thead>
        <tbody>
          {expense.items.map((i, idx) => (
            // biome-ignore lint/suspicious/noArrayIndexKey: dòng phiếu cố định
            <tr key={idx} className="border-b">
              <td>{i.name}</td>
              <td className="text-center">{i.qty}</td>
              <td className="text-center">{i.unit}</td>
              <td className="text-right">{formatVnd(i.price)}</td>
              <td className="text-right">{formatVnd(i.qty * i.price)}</td>
            </tr>
          ))}
        </tbody>
      </table>
      <p className="mt-2 text-right text-base font-extrabold">Tổng: {formatVnd(expense.total)}</p>
      {expense.note && <p className="text-xs">Ghi chú: {expense.note}</p>}
      <div className="mt-8 grid grid-cols-2 text-center text-xs">
        <p>
          Người lập phiếu
          <br />
          <br />
          <br />
          {expense.by}
        </p>
        <p>
          Người nhận tiền
          <br />
          <br />
          <br />
          {expense.receiver}
        </p>
      </div>
      <button
        type="button"
        onClick={() => window.print()}
        className="mt-4 print:hidden px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300"
      >
        In lại
      </button>
    </div>
  )
}
