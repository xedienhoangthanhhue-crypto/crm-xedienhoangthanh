import { formatTime } from '@/shared/lib/format-datetime'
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
                <dl className="h-28 px-2 py-1.5 flex flex-col justify-between bg-amber-50 text-amber-900">
                  {(
                    [
                      ['Xuất vé', r.soldAt],
                      ['Quét vé', r.startedAt],
                      ['Trả khách', r.dropoffAt],
                    ] as const
                  ).map(([label, at]) => (
                    <div key={label} className="leading-tight">
                      <dt className="text-[10px]">{label}</dt>
                      <dd className="text-sm font-extrabold text-slate-900">{formatTime(at) || '—'}</dd>
                    </div>
                  ))}
                </dl>
                {r.photos[0] ? (
                  <a href={r.photos[0]} target="_blank" rel="noreferrer" className="relative block">
                    {/* biome-ignore lint/performance/noImgElement: ảnh riêng tư ký ngắn hạn */}
                    <img
                      src={r.photos[0]}
                      alt={`Khách xuống xe ${r.code}`}
                      loading="lazy"
                      className="h-28 w-full object-cover"
                    />
                    <span className="absolute left-0 bottom-0 bg-black/60 text-white px-1">📷 Xuống xe</span>
                  </a>
                ) : (
                  <div className="h-28 flex items-center justify-center bg-slate-50 text-slate-500 text-center px-1">
                    Thiếu ảnh xuống xe
                  </div>
                )}
              </div>
              <div className="p-2">
                <div className="font-bold text-imperial-800">{r.code}</div>
                <div className="text-slate-600">
                  Xe {r.cars || '—'} · {r.guests} khách
                </div>
                <div className="font-semibold text-slate-800">Lái xe: {r.drivers || '—'}</div>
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
