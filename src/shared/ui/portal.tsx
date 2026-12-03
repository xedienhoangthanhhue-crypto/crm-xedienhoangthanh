'use client'

import { useEffect, useState } from 'react'
import { createPortal } from 'react-dom'

/** Vẽ lớp phủ toàn màn hình thẳng vào <body> để không bị khung cha (transform/overflow) cắt xén. */
export function Portal({ children }: { children: React.ReactNode }) {
  const [mounted, setMounted] = useState(false)
  useEffect(() => setMounted(true), [])
  return mounted ? createPortal(children, document.body) : null
}
