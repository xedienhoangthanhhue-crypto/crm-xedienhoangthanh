'use client'

import { useState } from 'react'
import { formatVnd } from '@/shared/lib/format-vnd'
import {
  type OvertimeRate,
  overtimeLevel,
  rangeLabel,
  SHORT_TOUR_FREE_MIN,
  SHORT_TOUR_MIN,
} from '@/shared/lib/overtime-rate'
import { overtimeRef, vietQrUrl } from '@/shared/lib/viet-qr'
import type { OvertimeDue } from '../domain/driver'

type Props = { due: OvertimeDue; rates: OvertimeRate[] }

/** Chủ bảo để trống mã QR (27/12/2026). Chỉ đổi thành true khi chủ cho hiện. */
const SHOW_COMPANY_QR: boolean = false

/**
 * Báo lái xe chuyến đã trễ mấy phút và số tiền bù giờ máy chủ đã chốt (chủ chốt 27/12/2026, thay quyết định 21/12
 * chỉ hiện số phút). Bảng giá và mã QR công ty thu gọn, cần cho khách xem thì bấm mở.
 * Quầy vé vẫn là nơi ghi nhận tiền, màn này không có nút thu tiền.
 */
export function OvertimeDuePanel({ due, rates }: Props) {
  if (due.rows.length === 0) return null
  return (
    <div className="space-y-3">
      {due.rows.map((r) => (
        <DueCard key={r.code} row={r} bank={due.bank} rates={rates} />
      ))}
    </div>
  )
}

function DueCard({
  row: r,
  bank,
  rates,
}: {
  row: OvertimeDue['rows'][number]
  bank: OvertimeDue['bank']
  rates: OvertimeRate[]
}) {
  const [open, setOpen] = useState<'gia' | 'qr' | null>(null)
  // Quầy đang xin hủy khoản này thì chưa mời khách chuyển tiền
  const canPay = !r.pendingApproval
  const qr = canPay && SHOW_COMPANY_QR ? vietQrUrl(bank, r.amount, overtimeRef(r.code)) : ''
  const level = overtimeLevel(rates, r.minutes)
  const tab = (key: 'gia' | 'qr', label: string) => (
    <button
      type="button"
      aria-expanded={open === key}
      onClick={() => setOpen(open === key ? null : key)}
      className={`flex-1 rounded-xl border-2 border-rose-600 px-2 py-2 text-sm font-extrabold ${open === key ? 'bg-rose-600 text-white' : 'bg-white text-rose-700'}`}
    >
      {label} {open === key ? '▲' : '▼'}
    </button>
  )
  return (
    <div className="rounded-2xl border-2 border-rose-500 bg-rose-50 p-4 space-y-1">
      <div className="text-sm font-bold text-rose-800">⏱️ KHÁCH ĐÃ TRỄ GIỜ</div>
      <div className="text-4xl font-extrabold text-rose-700">Trễ {r.minutes} phút</div>
      <div className="text-2xl font-extrabold text-rose-700">Bù giờ: {formatVnd(r.amount)}</div>
      <div className="text-sm text-slate-700">
        {r.routeName} · đơn {r.code}
      </div>
      <p className="text-sm font-semibold text-slate-700">
        {r.pendingApproval
          ? 'Quầy đang xin hủy khoản này, chờ điều hành duyệt.'
          : 'Quầy vé sẽ xử lý bù giờ với khách.'}
      </p>
      {(rates.length > 0 || canPay) && (
        <div className="flex gap-2 pt-2">
          {rates.length > 0 && tab('gia', '📋 Bảng giá')}
          {canPay && tab('qr', '🏦 QR công ty')}
        </div>
      )}
      {open === 'gia' && (
        <table className="mt-2 w-full overflow-hidden rounded-xl bg-white text-base text-slate-900">
          <caption className="py-2 text-sm font-bold text-slate-700">Giá bù giờ cho mỗi xe</caption>
          <tbody>
            {(rates[0]?.fromMin ?? 0) > 1 && (
              <tr className="border-t border-slate-200">
                <td className="px-3 py-2">Trễ 1–{(rates[0]?.fromMin ?? 0) - 1} phút</td>
                <td className="px-3 py-2 text-right font-bold">Không thu</td>
              </tr>
            )}
            {rates.map((x, i) => (
              <tr
                key={x.fromMin}
                className={`border-t border-slate-200 ${x.fromMin === level ? 'bg-amber-200 font-extrabold' : ''}`}
              >
                <td className="px-3 py-2">{rangeLabel(rates, i)}</td>
                <td className="px-3 py-2 text-right font-bold">{formatVnd(x.amount)}</td>
              </tr>
            ))}
            <tr className="border-t border-slate-200">
              <td colSpan={2} className="px-3 py-2 text-sm font-semibold text-slate-700">
                Riêng gói {SHORT_TOUR_MIN} phút: trễ tới {SHORT_TOUR_FREE_MIN} phút không thu.
              </td>
            </tr>
          </tbody>
        </table>
      )}
      {open === 'qr' && canPay && !qr && (
        <p className="mt-2 rounded-xl bg-white p-4 text-center text-sm font-semibold text-slate-700">
          Chưa có mã QR.
        </p>
      )}
      {open === 'qr' && qr && (
        <div className="mt-2 rounded-xl bg-white p-3 text-center">
          {/* biome-ignore lint/performance/noImgElement: ảnh QR chuyển khoản của VietQR */}
          <img src={qr} alt="Mã QR chuyển khoản cho công ty" className="mx-auto w-64 h-auto" />
          <p className="mt-2 text-sm font-semibold text-slate-700">
            Khách chuyển xong, báo quầy vé kiểm tra tiền đã về.
          </p>
        </div>
      )}
    </div>
  )
}
