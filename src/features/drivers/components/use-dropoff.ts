'use client'

import { useState } from 'react'
import { createClient } from '@/lib/supabase/browser'
import { NETWORK_ERROR, safeAction } from '@/shared/errors'
import { type DropoffResult, finishTripAction } from '../actions'
import { photoPath } from '../domain/driver'
import { type Attempt, resend } from '../domain/resend'

export type DropoffShot = { orderCode: string; path: string; place: string; blob: Blob }

const WAITS = [1500, 4000]

/** Ảnh vào kho riêng tư (ngoại lệ duy nhất cho phép client ghi Storage). Ảnh đã có sẵn = lần trước đã tới nơi. */
async function upload(shot: DropoffShot): Promise<Attempt<null>> {
  try {
    const { error } = await createClient()
      .storage.from('tra-khach')
      .upload(shot.path, shot.blob, { contentType: 'image/jpeg', upsert: false })
    if (!error || /exist|duplicate/i.test(error.message)) return { kind: 'done', data: null }
  } catch {
    /* mất mạng: báo rớt để gửi lại */
  }
  return { kind: 'lost', error: 'Chưa gửi được ảnh. Kiểm tra 4G/wifi.' }
}

async function finish(shot: DropoffShot): Promise<Attempt<DropoffResult>> {
  const res = await safeAction(
    finishTripAction({ orderCode: shot.orderCode, path: shot.path, place: shot.place }),
  )
  if (res.ok) return { kind: 'done', data: res.data }
  return { kind: res.error === NETWORK_ERROR ? 'lost' : 'refused', error: res.error }
}

/**
 * Báo trả khách: ảnh vào kho → MỘT lần gọi máy chủ gắn ảnh và đóng chuyến (0135).
 * Rớt mạng thì tự gửi lại đúng ảnh đó; vẫn không được thì giữ ảnh cho lái xe bấm GỬI LẠI.
 */
export function useDropoff(staffCode: string) {
  const [sending, setSending] = useState(false)
  const [unsent, setUnsent] = useState<{ shot: DropoffShot; error: string } | null>(null)

  async function send(shot: DropoffShot): Promise<DropoffResult | null> {
    setSending(true)
    setUnsent(null)
    try {
      const up = await resend(() => upload(shot), WAITS)
      const res = up.kind === 'done' ? await resend(() => finish(shot), WAITS) : up
      if (res.kind === 'done') return res.data
      setUnsent({ shot, error: res.error })
      return null
    } finally {
      setSending(false)
    }
  }

  const sendNew = (orderCode: string, place: string, blob: Blob) =>
    send({ orderCode, place, blob, path: photoPath(orderCode, staffCode, new Date()) })

  return { sending, unsent, send, sendNew }
}
