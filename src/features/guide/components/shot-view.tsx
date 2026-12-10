import { ZoomIn } from 'lucide-react'
import type { GuideShot } from '../types'

/** Các ảnh của một bước, xếp dọc. Ảnh điện thoại (dọc) đứng cạnh nhau khi màn đủ rộng. */
export function ShotList({ shots }: { shots: GuideShot[] }) {
  return (
    <div
      className={`grid gap-3 ${shots.length > 1 && shots.every((s) => s.height > s.width) ? 'grid-cols-2' : 'grid-cols-1'}`}
    >
      {shots.map((s) => (
        <ShotView key={s.src} shot={s} />
      ))}
    </div>
  )
}

/** Ảnh màn hình minh hoạ một bước. Bấm vào ảnh mở ảnh gốc ở tab mới để phóng to (điện thoại dùng hai ngón). */
export function ShotView({ shot }: { shot: GuideShot }) {
  const tall = shot.height > shot.width
  return (
    <figure className="space-y-1 print:break-inside-avoid">
      <a href={shot.src} target="_blank" rel="noreferrer" className="block" title="Bấm để xem ảnh to">
        {/* biome-ignore lint/performance/noImgElement: ảnh tĩnh nằm sau đăng nhập, next/image không lấy được qua proxy */}
        <img
          src={shot.src}
          alt={shot.alt}
          width={shot.width}
          height={shot.height}
          loading="lazy"
          decoding="async"
          className={`h-auto rounded-lg border border-slate-200 bg-slate-50 shadow-sm ${tall ? 'mx-auto w-full max-w-[300px]' : 'w-full'}`}
        />
      </a>
      <figcaption className="flex items-center gap-1 text-[11px] text-slate-500">
        <ZoomIn className="h-3.5 w-3.5 print:hidden" aria-hidden="true" />
        <span>
          {shot.alt}
          <span className="print:hidden"> · Bấm vào ảnh để xem to</span>
        </span>
      </figcaption>
    </figure>
  )
}
