import { formatTimeDate } from '@/shared/lib/format-datetime'
import type { GalleryItem } from '../domain/ticketing'

/** 📷 Kho ảnh trả khách theo ngày: chỉ xem, không đổi số liệu; đơn Hủy đã bị bỏ ở máy chủ. */
export function PhotoGallery({ day, rows }: { day: string; rows: GalleryItem[] }) {
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <div className="flex flex-wrap items-center gap-2 mb-2">
        <h3 className="text-sm font-bold text-slate-900 mr-auto">📷 Kho ảnh trả khách</h3>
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
        <div className="grid grid-cols-2 md:grid-cols-4 gap-3">
          {rows.map((r) => (
            <div key={r.code} className="rounded-lg border border-slate-200 overflow-hidden text-[11px]">
              <div className="grid grid-cols-2">
                {(
                  [
                    ['🎫 Vé', r.pickupPhotos],
                    ['📷 Xuống xe', r.photos],
                  ] as const
                ).map(([label, urls]) =>
                  urls[0] ? (
                    <a key={label} href={urls[0]} target="_blank" rel="noreferrer" className="relative block">
                      {/* biome-ignore lint/performance/noImgElement: ảnh riêng tư ký ngắn hạn */}
                      <img
                        src={urls[0]}
                        alt={`${label} ${r.code}`}
                        loading="lazy"
                        className="h-28 w-full object-cover"
                      />
                      <span className="absolute left-0 bottom-0 bg-black/60 text-white px-1">{label}</span>
                    </a>
                  ) : (
                    <div
                      key={label}
                      className="h-28 flex items-center justify-center bg-amber-50 text-amber-800 text-center px-1"
                    >
                      Thiếu ảnh {label.slice(2).toLowerCase()}
                    </div>
                  ),
                )}
              </div>
              <div className="p-2">
                <div className="font-bold text-imperial-800">{r.code}</div>
                <div className="text-slate-600">
                  Xe {r.cars || '—'} · {r.guests} khách
                </div>
                <div className="text-slate-500">
                  {r.pickupAt ? `Đón ${formatTimeDate(r.pickupAt)} · ` : ''}
                  Trả {formatTimeDate(r.dropoffAt ?? r.startedAt)}
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
