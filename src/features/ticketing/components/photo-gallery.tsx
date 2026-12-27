'use client'

import { useState } from 'react'
import { formatTime } from '@/shared/lib/format-datetime'
import type { GalleryItem, Punctuality } from '../domain/ticketing'

const PUNCTUAL_TONE: Record<Punctuality['kind'], string> = {
  dung_gio: 'bg-emerald-100 text-emerald-800',
  tre: 'bg-rose-600 text-white',
  khong_tinh: 'bg-slate-100 text-slate-600',
}

/** 📷 Kho ảnh trả khách theo ngày: chỉ xem, không đổi số liệu; đơn Hủy đã bị bỏ ở máy chủ. Ảnh chỉ tải khi bấm (đỡ tốn lưu lượng, 27/12/2026). */
export function PhotoGallery({ day, rows }: { day: string; rows: GalleryItem[] }) {
  const [all, setAll] = useState(false)
  const [shown, setShown] = useState<string[]>([])
  const hasPhoto = rows.some((r) => r.photos[0])
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <div className="flex flex-wrap items-center gap-2 mb-2">
        <h3 className="text-sm font-bold text-slate-900 mr-auto">📷 Kho ảnh trả khách</h3>
        {hasPhoto && !all && (
          <button
            type="button"
            onClick={() => setAll(true)}
            className="px-3 py-1 rounded-lg border border-slate-300 text-xs font-semibold"
          >
            Hiện tất cả ảnh
          </button>
        )}
        <form method="get" className="flex items-center gap-2 text-xs">
          <label htmlFor="gallery-day" className="text-slate-500">
            Ngày
          </label>
          <input
            id="gallery-day"
            type="date"
            name="anh"
            defaultValue={day}
            className="px-2 py-1 rounded-lg border border-slate-300"
          />
          <button type="submit" className="px-3 py-1 rounded-lg border border-slate-300 font-semibold">
            Xem
          </button>
        </form>
      </div>
      {rows.length === 0 ? (
        <div className="p-4 text-center bg-slate-50 border border-slate-200 rounded-xl text-xs text-slate-500">
          Chưa có ảnh trả khách trong ngày này.
        </div>
      ) : (
        // Đường kẻ ngang dọc chia ô như bảng: khung kẻ trên + trái, mỗi ô kẻ phải + dưới (không bị kẻ đôi)
        <div className="grid grid-cols-2 md:grid-cols-4 border-t-2 border-l-2 border-slate-400">
          {rows.map((r) => (
            <div
              key={r.code}
              className="flex flex-col p-1 md:p-2 border-r-2 border-b-2 border-slate-400 text-[11px]"
            >
              <div className="grid grid-cols-2 rounded-lg overflow-hidden">
                <dl className="h-28 p-1 flex flex-col gap-1 bg-amber-50">
                  <div className="flex justify-center gap-1 whitespace-nowrap text-[10px] leading-4 text-slate-600">
                    <dt>Xuất vé</dt>
                    <dd className="font-bold">{formatTime(r.soldAt) || '—'}</dd>
                  </div>
                  {/* Hai mốc quan trọng nhất của chuyến: làm nổi (chủ chốt 26/12/2026) */}
                  {(
                    [
                      ['Quét vé', r.startedAt, 'bg-emerald-600'],
                      ['Trả khách', r.dropoffAt, 'bg-imperial-700'],
                    ] as const
                  ).map(([label, at, tone]) => (
                    <div
                      key={label}
                      className={`flex-1 min-h-0 flex flex-col items-center justify-center rounded-md text-white ${tone}`}
                    >
                      <dt className="text-[10px] leading-3 font-semibold">{label}</dt>
                      <dd className="text-xl leading-6 font-extrabold">{formatTime(at) || '—'}</dd>
                    </div>
                  ))}
                </dl>
                {r.photos[0] && !all && !shown.includes(r.code) ? (
                  <button
                    type="button"
                    aria-label={`Xem ảnh khách xuống xe ${r.code}`}
                    onClick={() => setShown((s) => [...s, r.code])}
                    className="h-28 flex flex-col items-center justify-center gap-1 bg-slate-100 text-slate-700 font-bold hover:bg-slate-200"
                  >
                    <span aria-hidden="true" className="text-2xl">
                      📷
                    </span>
                    Xem ảnh
                  </button>
                ) : r.photos[0] ? (
                  <a href={r.photos[0]} target="_blank" rel="noreferrer" className="relative block">
                    {/* biome-ignore lint/performance/noImgElement: ảnh riêng tư, trình duyệt giữ 1 ngày */}
                    <img
                      src={r.photos[0]}
                      alt={`Khách xuống xe ${r.code}`}
                      loading="lazy"
                      className="h-28 w-full object-cover"
                    />
                    <span className="absolute left-0 bottom-0 bg-black/60 text-white px-1 text-[10px] whitespace-nowrap">
                      📷 Xuống xe
                    </span>
                  </a>
                ) : (
                  <div className="h-28 flex items-center justify-center bg-slate-50 text-slate-500 text-center px-1">
                    Thiếu ảnh xuống xe
                  </div>
                )}
              </div>
              <div className="flex-1 flex flex-col pt-2">
                {/* Máy tính: đúng giờ / trễ nằm bên phải; điện thoại hẹp thì xuống dòng riêng */}
                <div className="mb-1.5 flex-1 flex flex-col md:flex-row md:items-start gap-1.5">
                  <div className="flex-1 min-w-0">
                    <div className="font-bold text-imperial-800">{r.code}</div>
                    <div className="text-slate-700">
                      Xe <b>{r.cars || '—'}</b> · <b>{r.routeName || 'Chưa rõ gói'}</b>
                    </div>
                  </div>
                  {r.punctuality && (
                    <div
                      className={`px-2 py-1 rounded-md text-xs font-extrabold text-center whitespace-nowrap ${PUNCTUAL_TONE[r.punctuality.kind]}`}
                    >
                      {r.punctuality.label}
                    </div>
                  )}
                </div>
                <div className="px-2 py-1 rounded-md bg-amber-200 text-slate-900">
                  <div className="text-[10px] leading-3 font-semibold">Lái xe</div>
                  <div className="text-sm leading-5 font-extrabold">{r.drivers || '—'}</div>
                </div>
                {r.pickupPhotos[0] && (
                  <a
                    href={r.pickupPhotos[0]}
                    target="_blank"
                    rel="noreferrer"
                    className="text-imperial-700 underline"
                  >
                    Xem ảnh vé
                  </a>
                )}
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
