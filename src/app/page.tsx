import { redirect } from 'next/navigation'
import { logoutAction } from '@/features/auth'
import { getClaims } from '@/shared/auth/session'

export default async function Home() {
  const claims = await getClaims()
  if (!claims) redirect('/dang-nhap')
  // Khung ứng dụng (sidebar + header) làm ở M01.
  return (
    <main className="p-6 text-sm">
      <p>Đã đăng nhập. Khung giao diện sẽ làm ở module M01.</p>
      <form action={logoutAction} className="mt-3">
        <button type="submit" className="px-3 py-1.5 rounded-lg border border-slate-300">
          Đăng xuất
        </button>
      </form>
    </main>
  )
}
