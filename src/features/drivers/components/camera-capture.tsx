'use client'

import { useEffect, useRef, useState } from 'react'
import { Portal } from '@/shared/ui/portal'
import { clockText, PHOTO_MAX_EDGE, photoStamp, scaleToFit } from '../domain/driver'

type Props = {
  orderCode: string
  staffCode: string
  carCode: string
  onCancel: () => void
  /** Lái xe bấm "Gửi ảnh" trên ảnh đã xem lại. */
  onSend: (blob: Blob) => void
}

/**
 * Camera trong app: KHÔNG có nút chọn ảnh có sẵn. Ảnh được đóng dấu "mã đơn · lái xe · xe · ngày giờ",
 * nén cạnh dài 1280 px JPEG, xem lại trước khi gửi (03_GIAO_DIEN §4).
 */
export function CameraCapture({ orderCode, staffCode, carCode, onCancel, onSend }: Props) {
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

  useEffect(() => {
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
          // iOS Safari/Zalo: phải có thuộc tính muted + playsinline thật trên thẻ rồi gọi play() thì video mới chạy ngay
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
  }, [])

  // Vẽ từng khung hình từ video ẩn lên canvas hiển thị
  useEffect(() => {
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
  }, [])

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
    const { width, height } = scaleToFit(v.videoWidth, v.videoHeight, PHOTO_MAX_EDGE)
    const canvas = document.createElement('canvas')
    canvas.width = width
    canvas.height = height
    const g = canvas.getContext('2d')
    if (!g) return
    g.drawImage(v, 0, 0, width, height)
    const text = photoStamp(orderCode, staffCode, carCode, new Date())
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
    const blob = await new Promise<Blob | null>((ok) => canvas.toBlob(ok, 'image/jpeg', 0.7))
    if (!blob) {
      setError('Chụp không được, bấm CHỤP lại')
      return
    }
    setError('')
    setShot({ blob, url: URL.createObjectURL(blob) })
  }

  return (
    <Portal>
      <div
        role="dialog"
        aria-modal="true"
        aria-label="Chụp ảnh trả khách"
        className="fixed inset-0 z-[70] bg-black overflow-hidden"
      >
        {/* Video chạy ngầm (ẩn) — Zalo/iOS gắn trình phát + nút ▶ lên mọi <video> nhìn thấy được, nên hiển thị bằng canvas */}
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
            <button
              type="button"
              onClick={onCancel}
              className="flex-1 py-4 rounded-2xl bg-white/25 text-white text-lg font-bold"
            >
              Hủy
            </button>
            <button
              type="button"
              onClick={capture}
              className="flex-[2] py-4 rounded-2xl bg-emerald-500 text-white text-2xl font-extrabold shadow-lg"
            >
              📸 CHỤP
            </button>
          </div>
        )}
        {shot && (
          <div className="absolute inset-0 bg-black">
            <div className="absolute inset-x-0 top-0 px-3 pb-2 pt-[calc(0.6rem+env(safe-area-inset-top))] bg-black/60 text-white text-center text-sm font-semibold">
              👀 Xem lại ảnh — rõ khách xuống xe chưa?
            </div>
            {/* biome-ignore lint/performance/noImgElement: ảnh blob cục bộ, không qua tối ưu hoá của Next */}
            <img
              src={shot.url}
              alt="Ảnh vừa chụp"
              className="absolute inset-x-0 top-14 bottom-28 w-full  object-contain"
            />
            <div className="absolute inset-x-0 bottom-0 flex gap-3 p-3 pb-[calc(1.5rem+env(safe-area-inset-bottom))] bg-black/60">
              <button
                type="button"
                onClick={() => setShot(null)}
                className="flex-1 py-4 rounded-2xl bg-white/25 text-white text-lg font-bold"
              >
                ↺ Chụp lại
              </button>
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
