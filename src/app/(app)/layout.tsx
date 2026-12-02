import { redirect } from 'next/navigation'
import { logoutAction } from '@/features/auth'
import { AppShell, getAccess, hasSidebar, ROLE_LABEL, visibleNav } from '@/features/shell'
import { getClaims } from '@/shared/auth/session'

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  if (!(await getClaims())) redirect('/dang-nhap')
  const access = await getAccess()
  if (!access) redirect('/')
  return (
    <AppShell
      nav={visibleNav(access.permissions)}
      roleLabel={ROLE_LABEL[access.role] ?? access.role}
      userName={access.full_name}
      withSidebar={hasSidebar(access.role)}
      canLookup={access.permissions.includes('lead.lookup')}
      logout={logoutAction}
    >
      {children}
    </AppShell>
  )
}
