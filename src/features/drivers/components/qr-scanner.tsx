'use client'

import { useEffect, useRef, useState } from 'react'
import { Portal } from '@/shared/ui/portal'
import { ticketToken } from '../domain/ticket-qr'
import { decodeFrame, decodePhoto } from './qr-decode'

/** Ảnh thư viện cũ hơn mức này bị từ chối. */
const GALLERY_MAX_AGE_MS = 3 * 60_000

/**
 * Quét mã QR trên vé: mở camera là tự nhận, không phải bấm chụp. Chỉ khi máy không cho mở camera trong trang
 * (từ chối quyền, trình duyệt trong Zalo) mới hiện cách chụp ảnh mã. Máy chủ mới quyết định vé có đúng chuyến.
 */
export function QrScanner({
  onToken,
  onCancel,
}: {
  onToken: (token: string, viaGallery: boolean) => void
  onCancel: () => void
}) {
  // Portal vẽ trễ một nhịp nên giữ thẻ video bằng state: có thẻ rồi mới mở camera
  const [video, setVideo] = useState<HTMLVideoElement | null>(null)
  const [failed, setFailed] = useState(false)
  // Camera mở nhưng 8 giây chưa nhận được mã (nắng chói, vé mờ): hiện thêm nút chọn ảnh từ thư viện
  const [slow, setSlow] = useState(false)
  const [message, setMessage] = useState('')
  const done = useRef(onToken)
  done.current = onToken

  useEffect(() => {
    const t = window.setTimeout(() => setSlow(true), 8000)
    return () => window.clearTimeout(t)
  }, [])

  useEffect(() => {
    if (!video) return
    let stopped = false
    let stream: MediaStream | null = null
    let timer: number | undefined
    const fail = (why: string) => {
      if (stopped) return
      setFailed(true)
      setMessage(why)
    }
    const tick = () => {
      if (stopped) return
      const text = decodeFrame(video, video.videoWidth, video.videoHeight)
      const token = text ? ticketToken(text) : null
      if (token) {
        stopped = true
        navigator.vibrate?.(150)
        done.current(token, false)
        return
      }
      if (text) setMessage('Mã này không phải vé. Quét mã ở cuối vé xe điện.')
      timer = window.setTimeout(tick, 200)
    }
    if (/Zalo/i.test(navigator.userAgent) || !navigator.mediaDevices) {
      fail('Đang mở trong Zalo nên không quét được. Hãy mở bằng Chrome hoặc Safari.')
      return
    }
    navigator.mediaDevices
      .getUserMedia({ video: { facingMode: 'environment', width: { ideal: 1280 }, height: { ideal: 720 } } })
      .then(async (s) => {
        stream = s
        if (stopped) {
          for (const t of s.getTracks()) t.stop()
          return
        }
        video.srcObject = s
        await video.play()
        tick()
      })
      .catch(() => fail('Không mở được camera. Cho phép trình duyệt dùng camera rồi bấm quét lại.'))
    return () => {
      stopped = true
      window.clearTimeout(timer)
      for (const t of stream?.getTracks() ?? []) t.stop()
    }
  }, [video])

  /** Ảnh thư viện chỉ nhận khi vừa chụp trong 3 phút: ảnh cũ / ảnh người khác gửi bị từ chối. */
  async function readPhoto(file: File, viaGallery: boolean) {
    if (viaGallery && Date.now() - file.lastModified > GALLERY_MAX_AGE_MS) {
      setMessage('Ảnh quá cũ (chỉ nhận ảnh chụp trong 3 phút gần nhất). Hãy chụp lại mã QR trên vé.')
      return
    }
    setMessage('Đang đọc mã…')
    try {
      const bmp = await createImageBitmap(file, { imageOrientation: 'from-image' })
      const text = await decodePhoto(bmp, (t) => ticketToken(t) !== null)
      bmp.close()
      const token = text ? ticketToken(text) : null
      if (token) done.current(token, viaGallery)
      else
        setMessage(
          'Chưa đọc được mã. Chụp lại gần hơn một chút, rõ nét, thấy đủ cả ô vuông QR, tránh bóng chói.',
        )
    } catch {
      setMessage('Không đọc được ảnh, thử chụp lại.')
    }
  }

  return (
    <Portal>
      <div className="fixed inset-0 z-[70] bg-slate-950 text-white flex flex-col p-4 pb-[calc(1rem+env(safe-area-inset-bottom))] gap-3">
        <div className="text-center text-lg font-extrabold">Đưa mã QR trên vé vào khung</div>
        <div className="relative flex-1 min-h-0 overflow-hidden rounded-2xl bg-black">
          <video
            ref={setVideo}
            autoPlay
            playsInline
            muted
            className="absolute inset-0 h-full w-full object-cover"
          />
          {!failed && (
            <div className="pointer-events-none absolute inset-0 flex items-center justify-center">
              <div className="w-60 h-60 rounded-3xl border-4 border-emerald-400" />
            </div>
          )}
        </div>
        {message && (
          <p role="alert" className="text-center text-sm font-bold text-amber-300">
            {message}
          </p>
        )}
        {failed && (
          <label className="block w-full py-3 rounded-2xl font-bold text-center border border-white/40">
            Vẫn không được? Chụp ảnh mã QR
            <input
              type="file"
              accept="image/*"
              capture="environment"
              className="sr-only"
              onChange={(e) => {
                const f = e.target.files?.[0]
                e.target.value = ''
                if (f) void readPhoto(f, false)
              }}
            />
          </label>
        )}
        {(failed || slow) && (
          <label className="block w-full py-3 rounded-2xl font-bold text-center bg-violet-600">
            📷 Chọn ảnh mã QR từ thư viện
            <input
              type="file"
              accept="image/*"
              className="sr-only"
              onChange={(e) => {
                const f = e.target.files?.[0]
                e.target.value = ''
                if (f) void readPhoto(f, true)
              }}
            />
          </label>
        )}
        <button
          type="button"
          onClick={onCancel}
          className="w-full py-3 rounded-2xl border border-white/40 font-bold"
        >
          Đóng
        </button>
      </div>
    </Portal>
  )
}
