'use client'

import { createContext, useCallback, useContext, useMemo, useRef, useState } from 'react'

export type ToastKind = 'success' | 'warning' | 'error'
type ToastItem = { id: number; kind: ToastKind; message: string }
type ToastApi = (message: string, kind?: ToastKind) => void

const ToastContext = createContext<ToastApi | null>(null)

/** Tự tắt sau 4 giây (03_GIAO_DIEN §2). */
const AUTO_DISMISS_MS = 4000

const STYLE: Record<ToastKind, string> = {
  success: 'royal-gradient border-l-4 border-royalGold-400 text-white',
  warning: 'bg-amber-600 text-white',
  error: 'bg-rose-700 text-white',
}

export function ToastProvider({ children }: { children: React.ReactNode }) {
  const [items, setItems] = useState<ToastItem[]>([])
  const nextId = useRef(0)

  const dismiss = useCallback((id: number) => setItems((cur) => cur.filter((t) => t.id !== id)), [])
  const push = useCallback<ToastApi>(
    (message, kind = 'success') => {
      const id = nextId.current++
      setItems((cur) => [...cur, { id, kind, message }])
      setTimeout(() => dismiss(id), AUTO_DISMISS_MS)
    },
    [dismiss],
  )
  const api = useMemo(() => push, [push])

  return (
    <ToastContext.Provider value={api}>
      {children}
      <div className="fixed bottom-5 right-5 z-[70] flex flex-col gap-2 max-w-sm">
        {items.map((t) => (
          <div
            key={t.id}
            role={t.kind === 'error' ? 'alert' : 'status'}
            className={`flex items-start gap-3 px-4 py-3 rounded-xl shadow-lg text-xs font-medium ${STYLE[t.kind]}`}
          >
            <span className="flex-1">{t.message}</span>
            <button
              type="button"
              onClick={() => dismiss(t.id)}
              aria-label="Tắt thông báo"
              className="opacity-80 hover:opacity-100"
            >
              ✕
            </button>
          </div>
        ))}
      </div>
    </ToastContext.Provider>
  )
}

export function useToast(): ToastApi {
  const ctx = useContext(ToastContext)
  if (!ctx) throw new Error('useToast phải nằm trong <ToastProvider>')
  return ctx
}
