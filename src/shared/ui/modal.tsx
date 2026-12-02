'use client'

import { X } from 'lucide-react'
import { useEffect, useId, useRef } from 'react'

type ModalProps = {
  open: boolean
  onClose: () => void
  title: string
  subtitle?: string
  /** Chiều rộng tối đa, vd 'max-w-md' (mặc định như legacy). */
  size?: string
  children: React.ReactNode
}

/** Hộp thoại: đầu `royal-gradient`, tiêu đề vàng, nút X (03_GIAO_DIEN §2). Dùng thay `confirm()/prompt()` (AGENTS 33). */
export function Modal({ open, onClose, title, subtitle, size = 'max-w-md', children }: ModalProps) {
  const ref = useRef<HTMLDialogElement>(null)
  const titleId = useId()

  useEffect(() => {
    const dialog = ref.current
    if (!dialog) return
    if (open && !dialog.open) dialog.showModal()
    if (!open && dialog.open) dialog.close()
  }, [open])

  return (
    <dialog
      ref={ref}
      aria-labelledby={titleId}
      onClose={onClose}
      onKeyDown={(e) => {
        if (e.key === 'Escape') onClose()
      }}
      onClick={(e) => {
        if (e.target === ref.current) onClose()
      }}
      className={`m-auto w-full ${size} rounded-2xl p-0 shadow-2xl overflow-hidden bg-white text-slate-900 backdrop:bg-slate-900/60 backdrop:backdrop-blur-xs`}
    >
      <div className="royal-gradient px-4 py-3 flex items-start justify-between gap-3">
        <div>
          <h2 id={titleId} className="text-sm font-bold text-royalGold-400">
            {title}
          </h2>
          {subtitle && <p className="text-[11px] text-purple-200">{subtitle}</p>}
        </div>
        <button
          type="button"
          onClick={onClose}
          aria-label="Đóng"
          className="p-1 rounded-lg text-purple-200 hover:bg-white/10"
        >
          <X className="w-5 h-5" />
        </button>
      </div>
      <div className="p-4 max-h-[75vh] overflow-y-auto custom-scrollbar">{children}</div>
    </dialog>
  )
}
