import type { Metadata } from 'next'
import { notFound } from 'next/navigation'
import { PublicTripView } from '@/features/dispatch'
import { getPublicTrip } from '@/features/dispatch/server'

export const metadata: Metadata = {
  title: 'Tra cứu chuyến đi · Xe Điện Hoàng Thành',
  robots: { index: false, follow: false },
}

/** Trang công khai cho khách quét QR trên vé. Không cần đăng nhập; chỉ đọc qua RPC `public_trip_status`. */
export default async function VeCongKhaiPage({ params }: { params: Promise<{ token: string }> }) {
  const { token } = await params
  const trip = await getPublicTrip(token)
  if (!trip) notFound()
  return <PublicTripView trip={trip} />
}
