'use client'

import { useState } from 'react'
import { findInQueue, type WaitData, waitedMinutes } from '../domain/waitlist'

/** Ô "Khách hỏi đứng thứ mấy?": tra ngay trên danh sách đang hiển thị, không gọi máy chủ. */
export function QueueLookup({ data }: { data: WaitData }) {
  const [q, setQ] = useState('')
  const found = findInQueue(data.rows, q)
  return (
    <div className="bg-white rounded-xl border border-slate-200 p-3 space-y-2">
      <label htmlFor="wl-lookup" className="block text-sm font-bold text-slate-800">
        🔎 Khách hỏi đứng thứ mấy?
      </label>
      <input
        id="wl-lookup"
        value={q}
        onChange={(e) => setQ(e.target.value)}
        autoComplete="off"
        inputMode="search"
        placeholder="Số thứ tự, 3–4 số cuối SĐT, số điện thoại hoặc tên khách"
        className="w-full px-3 py-2 rounded-lg border border-slate-300 text-sm focus:border-amber-500 focus:outline-none"
      />
      {q.trim() !== '' && found.length === 0 && (
        <p className="text-xs text-slate-500">
          Không thấy khách nào khớp trong hàng chờ (có thể đã được bán vé, hủy, hoặc chưa đăng ký).
        </p>
      )}
      {found.map((f) => (
        <div
          key={f.row.id}
          className="rounded-lg border border-amber-300 bg-amber-50 p-2.5 text-sm text-slate-900"
        >
          <div className="font-extrabold">
            Khách số #{f.row.seq} ·{' '}
            {f.position === 1 ? 'đứng ĐẦU hàng chờ' : `đứng thứ ${f.position} trong hàng chờ`}
          </div>
          <div className="text-xs text-slate-700 mt-0.5">
            {f.row.phone || f.row.name || 'Khách không có SĐT'} · {f.row.guests} khách · {f.row.vehicles} xe ·
            đã chờ {waitedMinutes(f.row.createdAt, data.now)} phút
          </div>
          <div className="text-xs font-semibold mt-0.5">
            {f.row.status === 'da_goi'
              ? 'Đã được gọi, đang giữ chỗ — mời khách ra quầy mua vé.'
              : f.position === 1
                ? 'Không còn ai đứng trước.'
                : `Phía trước còn ${f.position - 1} đơn đăng ký (${f.aheadGuests} khách, ${f.aheadCars} xe).`}
          </div>
        </div>
      ))}
    </div>
  )
}
