'use client'

import { useEffect, useRef } from 'react'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { type Bank, type ReceiptMode, type ReceiptOrder, receiptText } from '../domain/receipt'
import { ReceiptView } from './receipt-view'
import { SendTicketImage } from './send-ticket-image'

type TicketProps = { order: ReceiptOrder; mode: ReceiptMode; bank: Bank | null }

/** Một tờ vé kèm thanh nút phía trên (nút ẩn khi in). */
function Ticket({ order, mode, bank, first }: TicketProps & { first: boolean }) {
  const paper = useRef<HTMLDivElement>(null)
  return (
    <div style={first ? undefined : { breakBefore: 'page' }}>
      <div className="no-print flex flex-wrap items-center gap-2 p-3 bg-slate-100 text-xs">
        {first && (
          <button
            type="button"
            onClick={() => window.print()}
            className="px-3 py-1.5 rounded-lg font-bold gold-gradient text-imperial-900"
          >
            🖨️ In lại
          </button>
        )}
        <SendTicketImage
          target={paper}
          name={`${mode === 'bugio' ? 've-bu-gio' : 've'}-${order.code}`}
          text={receiptText(order, mode, bank, formatTimeDate(order.createdAt), formatVnd)}
        />
      </div>
      <div style={{ width: '74mm', margin: '0 auto', background: '#fff', padding: '0 4px 4px' }}>
        <div ref={paper}>
          <ReceiptView order={order} mode={mode} bank={bank} />
        </div>
      </div>
    </div>
  )
}

/** Trang in 80mm: tự gọi `window.print()` khi mở (M03). Nút in lại và gửi Zalo ẩn khi in. */
export function PrintReceipt({
  order,
  mode,
  bank,
  autoPrint,
  more = [],
}: TicketProps & {
  /** Vé còn lại của đoàn nhiều xe (mỗi xe một vé), in nối tiếp trên cùng cuộn giấy */
  more?: ReceiptOrder[]
  autoPrint: boolean
}) {
  useEffect(() => {
    if (!autoPrint) return
    const t = setTimeout(() => window.print(), 300)
    return () => clearTimeout(t)
  }, [autoPrint])

  return (
    <div>
      {/* Lề trên bằng 0 để chữ sát mép trên (chủ chốt 25/12/2026); đoạn hở còn lại là khoảng từ đầu in tới dao cắt của máy */}
      <style>
        {
          '@page{size:80mm auto;margin:0 3mm 3mm} @media print{.no-print{display:none!important} body{background:#fff}}'
        }
      </style>
      {[order, ...more].map((o, i) => (
        <Ticket key={o.code} order={o} mode={mode} bank={bank} first={i === 0} />
      ))}
    </div>
  )
}
