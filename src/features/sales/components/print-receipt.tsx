'use client'

import { useEffect, useState } from 'react'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { type Bank, type ReceiptMode, type ReceiptOrder, receiptText } from '../domain/receipt'
import { ReceiptView } from './receipt-view'

/** Trang in 80mm: tự gọi `window.print()` khi mở (M03). Nút in lại và copy Zalo ẩn khi in. */
export function PrintReceipt({
  order,
  mode,
  bank,
  autoPrint,
  more = [],
}: {
  order: ReceiptOrder
  /** Vé còn lại của đoàn nhiều xe (mỗi xe một vé), in nối tiếp trên cùng cuộn giấy */
  more?: ReceiptOrder[]
  mode: ReceiptMode
  bank: Bank | null
  autoPrint: boolean
}) {
  const [copied, setCopied] = useState('')

  useEffect(() => {
    if (!autoPrint) return
    const t = setTimeout(() => window.print(), 300)
    return () => clearTimeout(t)
  }, [autoPrint])

  async function copy() {
    const text = receiptText(order, mode, bank, formatTimeDate(order.createdAt), formatVnd)
    try {
      await navigator.clipboard.writeText(text)
      setCopied('Đã copy phiếu thu — dán vào Zalo gửi khách')
    } catch {
      setCopied('Không copy được, hãy chép tay nội dung phiếu')
    }
  }

  return (
    <div>
      {/* Lề trên bằng 0 để chữ sát mép trên (chủ chốt 25/12/2026); đoạn hở còn lại là khoảng từ đầu in tới dao cắt của máy */}
      <style>
        {
          '@page{size:80mm auto;margin:0 3mm 3mm} @media print{.no-print{display:none!important} body{background:#fff}}'
        }
      </style>
      <div className="no-print flex flex-wrap items-center gap-2 p-3 bg-slate-100 text-xs">
        <button
          type="button"
          onClick={() => window.print()}
          className="px-3 py-1.5 rounded-lg font-bold gold-gradient text-imperial-900"
        >
          🖨️ In lại
        </button>
        <button
          type="button"
          onClick={copy}
          className="px-3 py-1.5 rounded-lg border border-slate-300 bg-white font-semibold"
        >
          Copy gửi Zalo
        </button>
        <span role="status" className="text-emerald-700">
          {copied}
        </span>
      </div>
      <div style={{ width: '74mm', margin: '0 auto', background: '#fff', padding: '0 4px 4px' }}>
        <ReceiptView order={order} mode={mode} bank={bank} />
        {more.map((m) => (
          <div key={m.code} className="mt-3 print:mt-0" style={{ breakBefore: 'page' }}>
            <ReceiptView order={m} mode={mode} bank={bank} />
          </div>
        ))}
      </div>
    </div>
  )
}
