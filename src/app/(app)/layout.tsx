import { redirect } from 'next/navigation'
import { logoutAction } from '@/features/auth'
import { CheckinButton } from '@/features/hr'
import { getMyAttendance } from '@/features/hr/server'
import { AppShell, getAccess, hasSidebar, ROLE_LABEL, visibleNav } from '@/features/shell'
import { getClaims } from '@/shared/auth/session'

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  if (!(await getClaims())) redirect('/dang-nhap')
  const access = await getAccess()
  if (!access) redirect('/')
  const mine = await getMyAttendance()
  return (
    <AppShell
      nav={visibleNav(access.permissions)}
      roleLabel={ROLE_LABEL[access.role] ?? access.role}
      userName={access.full_name}
      withSidebar={hasSidebar(access.role)}
      canLookup={access.permissions.includes('lead.lookup')}
      logout={logoutAction}
      headerSlot={mine ? <CheckinButton last={{ kind: mine.lastKind, at: mine.lastAt }} /> : null}
    >
      {children}
    </AppShell>
  )
}
