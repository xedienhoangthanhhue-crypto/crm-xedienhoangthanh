import { redirect } from 'next/navigation'
import { logoutAction } from '@/features/auth'
import { getAccess, homeHref } from '@/features/shell'
import { getClaims } from '@/shared/auth/session'
import { vi } from '@/shared/i18n/vi'

export default async function Home() {
  if (!(await getClaims())) redirect('/dang-nhap')
  const access = await getAccess()
  const home = access ? homeHref(access.role, access.permissions) : null
  if (home) redirect(home)
  return (
    <main className="min-h-screen flex items-center justify-center p-4 royal-gradient">
      <div className="bg-white rounded-2xl w-full max-w-sm shadow-2xl p-6 text-sm space-y-3">
        <h1 className="font-serif font-bold text-lg text-imperial-800">
          {access ? vi.shell.noPermission : vi.shell.noStaffTitle}
        </h1>
        {!access && <p className="text-slate-600">{vi.shell.noStaffBody}</p>}
        <form action={logoutAction}>
          <button type="submit" className="px-3 py-1.5 rounded-lg border border-slate-300 hover:bg-slate-100">
            {vi.shell.logout}
          </button>
        </form>
      </div>
    </main>
  )
}
