'use client'

import jsQR from 'jsqr'
import { useEffect, useRef, useState } from 'react'
import { Portal } from '@/shared/ui/portal'
import { ticketToken } from '../domain/ticket-qr'

function decode(source: CanvasImageSource, width: number, height: number): string | null {
  if (!width || !height) return null
  const scale = Math.min(1, 900 / Math.max(width, height))
  const canvas = document.createElement('canvas')
  canvas.width = Math.round(width * scale)
  canvas.height = Math.round(height * scale)
  const ctx = canvas.getContext('2d', { willReadFrequently: true })
  if (!ctx) return null
  ctx.drawImage(source, 0, 0, canvas.width, canvas.height)
  const img = ctx.getImageData(0, 0, canvas.width, canvas.height)
  return jsQR(img.data, img.width, img.height)?.data ?? null
}

/**
 * Quét mã QR trên vé. Camera trong trang quét liên tục; máy không cho (iPhone / Zalo) thì bấm
 * "Chụp mã QR" dùng camera gốc. Chỉ trả token vé; máy chủ mới quyết định vé có đúng chuyến không.
 */
export function QrScanner({
  native,
  onToken,
  onCancel,
}: {
  native: boolean
  onToken: (token: string) => void
  onCancel: () => void
}) {
  const videoRef = useRef<HTMLVideoElement>(null)
  const [message, setMessage] = useState('')
  const done = useRef(onToken)
  done.current = onToken

  useEffect(() => {
    if (native) return
    let stopped = false
    let stream: MediaStream | null = null
    let timer: number | undefined
    const tick = () => {
      const v = videoRef.current
      if (stopped || !v) return
      const text = decode(v, v.videoWidth, v.videoHeight)
      const token = text ? ticketToken(text) : null
      if (token) {
        done.current(token)
        return
      }
      if (text) setMessage('Mã này không phải vé. Quét mã ở cuối vé xe điện.')
      timer = window.setTimeout(tick, 250)
    }
    navigator.mediaDevices
      ?.getUserMedia({ video: { facingMode: 'environment' } })
      .then(async (s) => {
        stream = s
        const v = videoRef.current
        if (stopped || !v) {
          for (const t of s.getTracks()) t.stop()
          return
        }
        v.srcObject = s
        await v.play()
        tick()
      })
      .catch(() => setMessage('Không mở được camera. Bấm “Chụp mã QR” bên dưới.'))
    return () => {
      stopped = true
      window.clearTimeout(timer)
      for (const t of stream?.getTracks() ?? []) t.stop()
    }
  }, [native])

  async function readPhoto(file: File) {
    setMessage('Đang đọc mã…')
    try {
      const bmp = await createImageBitmap(file)
      const text = decode(bmp, bmp.width, bmp.height)
      const token = text ? ticketToken(text) : null
      if (token) done.current(token)
      else setMessage('Chưa đọc được mã. Chụp lại gần hơn, rõ nét, đủ cả ô vuông.')
    } catch {
      setMessage('Không đọc được ảnh, thử chụp lại.')
    }
  }

  return (
    <Portal>
      <div className="fixed inset-0 z-[70] bg-slate-950 text-white flex flex-col p-4 pb-[calc(1rem+env(safe-area-inset-bottom))] gap-3">
        <div className="text-center text-lg font-extrabold">Quét mã QR trên vé của khách</div>
        <div className="flex-1 flex items-center justify-center overflow-hidden rounded-2xl">
          {native ? (
            <p className="text-center text-sm opacity-80">Bấm nút bên dưới, đưa camera vào mã ở cuối vé.</p>
          ) : (
            <video ref={videoRef} playsInline muted className="max-h-full w-full object-cover rounded-2xl" />
          )}
        </div>
        {message && (
          <p role="alert" className="text-center text-sm font-bold text-amber-300">
            {message}
          </p>
        )}
        <label className="block w-full py-4 rounded-2xl text-lg font-extrabold text-center bg-emerald-600">
          📷 Chụp mã QR
          <input
            type="file"
            accept="image/*"
            capture="environment"
            className="sr-only"
            onChange={(e) => {
              const f = e.target.files?.[0]
              e.target.value = ''
              if (f) void readPhoto(f)
            }}
          />
        </label>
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
