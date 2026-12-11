import { createServerClient } from '@supabase/ssr'
import { type NextRequest, NextResponse } from 'next/server'

const PUBLIC = ['/dang-nhap', '/kich-hoat']
/** Mở cho mọi người, kể cả đã đăng nhập (khách quét QR trên vé). Chỉ đọc dữ liệu tối thiểu qua RPC. */
const OPEN = ['/ve/', '/tivi', '/luot']

/** Làm mới phiên + chặn route chưa đăng nhập. Mặc định TỪ CHỐI (AGENTS 7). Quyền chi tiết kiểm ở Server Action/RPC. */
export async function proxy(request: NextRequest) {
  let response = NextResponse.next({ request })
  if (OPEN.some((p) => request.nextUrl.pathname.startsWith(p))) return NextResponse.next({ request })
  const supabase = createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL ?? '',
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY ?? '',
    {
      cookies: {
        getAll: () => request.cookies.getAll(),
        setAll: (items) => {
          for (const { name, value } of items) request.cookies.set(name, value)
          response = NextResponse.next({ request })
          for (const { name, value, options } of items) response.cookies.set(name, value, options)
        },
      },
    },
  )
  const { data } = await supabase.auth.getClaims()
  const isPublic = PUBLIC.some((p) => request.nextUrl.pathname.startsWith(p))
  if (!data?.claims && !isPublic) return NextResponse.redirect(new URL('/dang-nhap', request.url))
  if (data?.claims && isPublic) return NextResponse.redirect(new URL('/', request.url))
  return response
}

export const config = {
  matcher: ['/((?!_next/static|_next/image|favicon.ico|manifest.webmanifest|sw.js|icons/).*)'],
}
