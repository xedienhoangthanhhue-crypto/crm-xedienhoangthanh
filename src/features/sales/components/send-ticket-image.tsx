'use client'

import { type RefObject, useRef, useState } from 'react'
import { elementToPng } from '@/shared/lib/element-to-png'

/**
 * Gửi ẢNH tờ vé qua Zalo (chủ chốt 26/12/2026). Trang web không tự gửi thẳng vào Zalo được, nên:
 * - Điện thoại: mở bảng chia sẻ của máy, chọn Zalo rồi chọn khách.
 * - Máy tính: copy ảnh, qua Zalo nhấn Ctrl + V.
 * Máy không cho ảnh thì copy chữ như trước.
 */
export function SendTicketImage({
  target,
  name,
  text,
}: {
  target: RefObject<HTMLElement | null>
  /** Tên tệp ảnh, không có đuôi */
  name: string
  text: string
}) {
  const [note, setNote] = useState<{ ok: boolean; msg: string } | null>(null)
  // Giữ ảnh đã chụp: bấm lần 2 gửi được ngay (điện thoại chỉ cho mở bảng chia sẻ khi còn "vừa bấm")
  const shot = useRef<Promise<Blob> | null>(null)

  function capture(): Promise<Blob> {
    if (!shot.current) {
      const el = target.current
      shot.current = el ? elementToPng(el) : Promise.reject(new Error('Chưa thấy tờ vé'))
      shot.current.catch(() => {
        shot.current = null
      })
    }
    return shot.current
  }

  async function copyText() {
    try {
      await navigator.clipboard.writeText(text)
      setNote({ ok: false, msg: 'Máy này không copy được ảnh, đã copy phần chữ. Dán vào Zalo gửi khách.' })
    } catch {
      setNote({ ok: false, msg: 'Không copy được. Hãy chụp màn hình tờ vé rồi gửi khách.' })
    }
  }

  async function send() {
    setNote(null)
    if (window.matchMedia('(pointer: coarse)').matches && typeof navigator.canShare === 'function') {
      try {
        const file = new File([await capture()], `${name}.png`, { type: 'image/png' })
        if (navigator.canShare({ files: [file] })) {
          await navigator.share({ files: [file] })
          return
        }
      } catch (e) {
        const kind = e instanceof Error ? e.name : ''
        if (kind === 'AbortError') return // tự bấm đóng bảng chia sẻ
        if (kind === 'NotAllowedError') {
          setNote({ ok: true, msg: 'Ảnh vé đã sẵn sàng, bấm lại nút này một lần nữa để gửi.' })
          return
        }
      }
    }
    try {
      // Đưa thẳng lời hứa vào ClipboardItem: Safari chỉ cho copy khi gọi ngay lúc bấm
      await navigator.clipboard.write([new ClipboardItem({ 'image/png': capture() })])
      setNote({
        ok: true,
        msg: 'Đã copy ảnh vé. Mở Zalo, bấm vào khung chat của khách, nhấn Ctrl + V rồi Enter.',
      })
    } catch {
      await copyText()
    }
  }

  return (
    <>
      <button
        type="button"
        onClick={send}
        className="px-3 py-1.5 rounded-lg bg-blue-600 text-white font-bold text-xs"
      >
        📤 Gửi ảnh vé qua Zalo
      </button>
      {note && (
        <span
          role="status"
          className={`text-xs font-semibold ${note.ok ? 'text-emerald-700' : 'text-amber-700'}`}
        >
          {note.msg}
        </span>
      )}
    </>
  )
}
