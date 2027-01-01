'use client'

import { useEffect, useRef, useState } from 'react'
import { Portal } from '@/shared/ui/portal'
import { clockText, PHOTO_MAX_EDGE, PHOTO_QUALITY, photoStamp, scaleToFit } from '../domain/driver'

type Props = {
  orderCode: string
  staffCode: string
  carCode: string
  /** 'pickup' = ảnh vé lúc đón khách; mặc định 'dropoff' = ảnh khách xuống xe. */
  kind?: 'pickup' | 'dropoff'
  /** iPhone/Zalo: ảnh đã chụp bằng camera gốc của máy (input capture). Không có → dùng camera trong trang. */
  file?: File | null | undefined
  /** Chế độ camera gốc: chụp lại → nhận ảnh mới. */
  onPickFile?: (f: File) => void
  onCancel: () => void
  /** Lái xe bấm "Gửi ảnh" trên ảnh đã xem lại. */
  onSend: (blob: Blob) => void
}

/** Vẽ ảnh + đóng dấu "mã đơn · lái xe · xe · ngày giờ", nén cạnh dài PHOTO_MAX_EDGE, JPEG PHOTO_QUALITY. */
async function stampToBlob(
  source: CanvasImageSource,
  srcW: number,
  srcH: number,
  text: string,
): Promise<Blob | null> {
  const { width, height } = scaleToFit(srcW, srcH, PHOTO_MAX_EDGE)
  const canvas = document.createElement('canvas')
  canvas.width = width
  canvas.height = height
  const g = canvas.getContext('2d')
  if (!g) return null
  g.drawImage(source, 0, 0, width, height)
  let fs = Math.max(18, Math.round(Math.min(width, height) / 28))
  g.font = `bold ${fs}px sans-serif`
  while (fs > 12 && g.measureText(text).width > width - fs) {
    fs -= 1
    g.font = `bold ${fs}px sans-serif`
  }
  g.fillStyle = 'rgba(0,0,0,0.6)'
  g.fillRect(0, height - fs * 1.8, width, fs * 1.8)
  g.fillStyle = '#fff'
  g.fillText(text, fs * 0.5, height - fs * 0.55)
  return new Promise<Blob | null>((ok) => canvas.toBlob(ok, 'image/jpeg', PHOTO_QUALITY))
}

/**
 * Camera: KHÔNG có nút chọn ảnh có sẵn. Ảnh được đóng dấu, nén, xem lại trước khi gửi (03_GIAO_DIEN §4).
 * Có hai đường: camera trong trang (Android/máy tính) và camera gốc qua input capture (iPhone/Zalo,
 * vì Zalo ép mọi luồng camera trong trang thành trình phát video toàn màn hình).
 */
export function CameraCapture({
  orderCode,
  staffCode,
  carCode,
  kind = 'dropoff',
  file,
  onPickFile,
  onCancel,
  onSend,
}: Props) {
  const fileMode = file !== undefined
  const video = useRef<HTMLVideoElement>(null)
  const preview = useRef<HTMLCanvasElement>(null)
  const stream = useRef<MediaStream | null>(null)
  const [error, setError] = useState('')
  const [paused, setPaused] = useState(false)
  const [clock, setClock] = useState(() => clockText(new Date()))
  const [shot, setShot] = useState<{ blob: Blob; url: string } | null>(null)

  useEffect(() => {
    const id = setInterval(() => setClock(clockText(new Date())), 1000)
    return () => clearInterval(id)
  }, [])

  // Camera trong trang
  useEffect(() => {
    if (fileMode) return
    let cancelled = false
    if (!navigator.mediaDevices?.getUserMedia) {
      setError('Điện thoại/trình duyệt này không mở được camera. Dùng Chrome bản mới.')
      return
    }
    navigator.mediaDevices
      .getUserMedia({
        video: { facingMode: { ideal: 'environment' }, width: { ideal: 1920 }, height: { ideal: 1080 } },
        audio: false,
      })
      .then((s) => {
        if (cancelled) {
          for (const t of s.getTracks()) t.stop()
          return
        }
        stream.current = s
        const v = video.current
        if (v) {
          v.muted = true
          v.setAttribute('muted', '')
          v.setAttribute('playsinline', '')
          v.setAttribute('webkit-playsinline', '')
          v.srcObject = s
          v.play().catch(() => setPaused(true))
        }
      })
      .catch(() =>
        setError(
          'Chưa mở được camera. Bấm biểu tượng 🔒 trên thanh địa chỉ → cho phép Máy ảnh, rồi bấm lại.',
        ),
      )
    return () => {
      cancelled = true
      for (const t of stream.current?.getTracks() ?? []) t.stop()
    }
  }, [fileMode])

  // Vẽ từng khung hình từ video ẩn lên canvas hiển thị
  useEffect(() => {
    if (fileMode) return
    let raf = 0
    const draw = () => {
      const v = video.current
      const c = preview.current
      if (v && c && v.videoWidth > 0 && v.readyState >= 2) {
        if (c.width !== v.videoWidth || c.height !== v.videoHeight) {
          c.width = v.videoWidth
          c.height = v.videoHeight
        }
        c.getContext('2d')?.drawImage(v, 0, 0)
      }
      raf = requestAnimationFrame(draw)
    }
    raf = requestAnimationFrame(draw)
    return () => cancelAnimationFrame(raf)
  }, [fileMode])

  // Camera gốc: đóng dấu ảnh vừa chụp rồi cho xem lại
  useEffect(() => {
    if (!file) return
    let cancelled = false
    const url = URL.createObjectURL(file)
    const img = new Image()
    img.onload = async () => {
      const blob = await stampToBlob(
        img,
        img.naturalWidth,
        img.naturalHeight,
        `${kind === 'pickup' ? 'ĐÓN' : 'TRẢ'} · ${photoStamp(orderCode, staffCode, carCode, new Date())}`,
      )
      URL.revokeObjectURL(url)
      if (cancelled) return
      if (!blob) {
        setError('Xử lý ảnh không được, bấm Chụp lại')
        return
      }
      setError('')
      setShot({ blob, url: URL.createObjectURL(blob) })
    }
    img.onerror = () => {
      URL.revokeObjectURL(url)
      if (!cancelled) setError('Không đọc được ảnh, bấm Chụp lại')
    }
    img.src = url
    return () => {
      cancelled = true
    }
  }, [file, orderCode, staffCode, carCode, kind])

  useEffect(() => {
    return () => {
      if (shot) URL.revokeObjectURL(shot.url)
    }
  }, [shot])

  async function capture() {
    const v = video.current
    if (!v?.videoWidth) {
      setError('Camera chưa sẵn sàng, đợi 1 giây rồi chụp')
      return
    }
    const blob = await stampToBlob(
      v,
      v.videoWidth,
      v.videoHeight,
      `${kind === 'pickup' ? 'ĐÓN' : 'TRẢ'} · ${photoStamp(orderCode, staffCode, carCode, new Date())}`,
    )
    if (!blob) {
      setError('Chụp không được, bấm CHỤP lại')
      return
    }
    setError('')
    setShot({ blob, url: URL.createObjectURL(blob) })
  }

  function picked(e: React.ChangeEvent<HTMLInputElement>) {
    const f = e.target.files?.[0]
    e.target.value = ''
    if (f) {
      setShot(null)
      onPickFile?.(f)
    }
  }

  const retakeClass = 'flex-1 py-4 rounded-2xl bg-white/25 text-white text-lg font-bold text-center'

  return (
    <Portal>
      <div
        role="dialog"
        aria-modal="true"
        aria-label={kind === 'pickup' ? 'Chụp ảnh vé khi đón khách' : 'Chụp ảnh trả khách'}
        className="fixed inset-0 z-[70] bg-black overflow-hidden"
      >
        {!fileMode && (
          <>
            {/* Video chạy ngầm (ẩn); hiển thị bằng canvas */}
            <video
              ref={video}
              autoPlay
              playsInline
              muted
              disablePictureInPicture
              onPlaying={() => setPaused(false)}
              className="pointer-events-none absolute left-0 top-0 h-px w-px opacity-0"
            >
              <track kind="captions" />
            </video>
            <canvas ref={preview} className="absolute inset-0 h-full w-full object-cover" />
            {paused && !shot && (
              <button
                type="button"
                onClick={() => video.current?.play().catch(() => undefined)}
                className="absolute inset-0 m-auto h-16 w-64 rounded-2xl bg-white/90 text-lg font-extrabold text-slate-900"
              >
                ▶ Chạm để bật camera
              </button>
            )}
          </>
        )}
        <div className="absolute inset-x-0 top-0 px-3 pb-2 pt-[calc(0.6rem+env(safe-area-inset-top))] bg-black/55 text-white text-center">
          <div className="text-sm font-semibold">📷 Chụp khách vừa xuống xe · {orderCode}</div>
          <div className="text-lg font-extrabold text-yellow-300">{clock}</div>
          {error && (
            <p role="alert" className="text-xs font-semibold text-rose-300">
              {error}
            </p>
          )}
        </div>
        {!shot && (
          <div className="absolute inset-x-0 bottom-0 flex gap-3 p-3 pb-[calc(1.5rem+env(safe-area-inset-bottom))] bg-black/55">
            <button type="button" onClick={onCancel} className={retakeClass}>
              Hủy
            </button>
            {fileMode ? (
              <label className="flex-[2] py-4 rounded-2xl bg-emerald-500 text-white text-xl font-extrabold shadow-lg text-center">
                {file ? '⏳ Đang xử lý ảnh…' : '📸 MỞ CAMERA'}
                <input
                  type="file"
                  accept="image/*"
                  capture="environment"
                  onChange={picked}
                  className="sr-only"
                />
              </label>
            ) : (
              <button
                type="button"
                onClick={capture}
                className="flex-[2] py-4 rounded-2xl bg-emerald-500 text-white text-2xl font-extrabold shadow-lg"
              >
                📸 CHỤP
              </button>
            )}
          </div>
        )}
        {shot && (
          <div className="absolute inset-0 bg-black">
            <div className="absolute inset-x-0 top-0 px-3 pb-2 pt-[calc(0.6rem+env(safe-area-inset-top))] bg-black/60 text-white text-center text-sm font-semibold">
              {kind === 'pickup'
                ? '👀 Xem lại ảnh — đọc rõ mã vé chưa?'
                : '👀 Xem lại ảnh — rõ khách xuống xe chưa?'}
            </div>
            {/* biome-ignore lint/performance/noImgElement: ảnh blob cục bộ, không qua tối ưu hoá của Next */}
            <img
              src={shot.url}
              alt="Ảnh vừa chụp"
              className="absolute inset-x-0 top-14 bottom-28 w-full object-contain"
            />
            <div className="absolute inset-x-0 bottom-0 flex gap-3 p-3 pb-[calc(1.5rem+env(safe-area-inset-bottom))] bg-black/60">
              {fileMode ? (
                <label className={retakeClass}>
                  ↺ Chụp lại
                  <input
                    type="file"
                    accept="image/*"
                    capture="environment"
                    onChange={picked}
                    className="sr-only"
                  />
                </label>
              ) : (
                <button type="button" onClick={() => setShot(null)} className={retakeClass}>
                  ↺ Chụp lại
                </button>
              )}
              <button
                type="button"
                onClick={() => onSend(shot.blob)}
                className="flex-[2] py-4 rounded-2xl bg-emerald-500 text-white text-xl font-extrabold shadow-lg"
              >
                ✅ GỬI ẢNH · XONG CHUYẾN
              </button>
            </div>
          </div>
        )}
      </div>
    </Portal>
  )
}
