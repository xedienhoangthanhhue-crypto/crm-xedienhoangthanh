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
              {r.photos.length === 0 ? (
                <div className="h-28 flex items-center justify-center bg-slate-50 text-slate-400">
                  Không tải được ảnh
                </div>
              ) : (
                <a href={r.photos[0]} target="_blank" rel="noreferrer">
                  {/* biome-ignore lint/performance/noImgElement: ảnh riêng tư ký ngắn hạn */}
                  <img
                    src={r.photos[0]}
                    alt={`Ảnh trả khách ${r.code}`}
                    loading="lazy"
                    className="h-28 w-full object-cover"
                  />
                </a>
              )}
              <div className="p-2">
                <div className="font-bold text-imperial-800">{r.code}</div>
                <div className="text-slate-600">
                  Xe {r.cars || '—'} · {r.guests} khách
                  {r.photos.length > 1 ? ` · ${r.photos.length} ảnh` : ''}
                </div>
                <div className="text-slate-500">{formatTimeDate(r.dropoffAt ?? r.startedAt)}</div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  )
}
