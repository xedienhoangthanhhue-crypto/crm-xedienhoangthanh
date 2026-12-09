import type { Metadata } from 'next'
import { GuideHub, guideData } from '@/features/guide'
import { getAccess } from '@/features/shell'

export const metadata: Metadata = { title: 'Hướng dẫn & SOP' }

/** Mọi người đã đăng nhập đều xem được (layout đã chặn người chưa đăng nhập). */
export default async function GuidePage() {
  const access = await getAccess()
  return <GuideHub data={guideData} myRole={access?.role ?? ''} />
}
