import type { Metadata, Viewport } from 'next'
import { Be_Vietnam_Pro, Playfair_Display } from 'next/font/google'
import { ToastProvider } from '@/shared/ui/toast'
import './globals.css'

const beVietnam = Be_Vietnam_Pro({
  subsets: ['vietnamese', 'latin'],
  weight: ['300', '400', '500', '600', '700'],
  variable: '--font-be-vietnam',
})
const playfair = Playfair_Display({
  subsets: ['vietnamese', 'latin'],
  weight: ['600', '700'],
  variable: '--font-playfair',
})

export const metadata: Metadata = {
  title: 'Hoàng Thành CRM',
  description: 'Xe Điện Hoàng Thành · Đại Nội Huế',
  manifest: '/manifest.webmanifest',
}
export const viewport: Viewport = { themeColor: '#3b0764' }

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="vi" className={`${beVietnam.variable} ${playfair.variable}`}>
      <body className="font-sans">
        <ToastProvider>{children}</ToastProvider>
      </body>
    </html>
  )
}
