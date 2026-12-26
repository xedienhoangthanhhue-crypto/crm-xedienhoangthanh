import { redirect } from 'next/navigation'
import { logoutAction } from '@/features/auth'
import { RequestBell } from '@/features/dispatch'
import { getWaivePending } from '@/features/dispatch/server'
import { GpsArrival } from '@/features/fleet'
import { CheckinButton } from '@/features/hr'
import { getMyAttendance } from '@/features/hr/server'
import { NotificationBell } from '@/features/leads'
import { getMyNotifications } from '@/features/leads/server'
import { AppShell, getAccess, hasSidebar, ROLE_LABEL, visibleNav } from '@/features/shell'
import { getClaims } from '@/shared/auth/session'

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  if (!(await getClaims())) redirect('/dang-nhap')
  const access = await getAccess()
  if (!access) redirect('/')
  const mine = await getMyAttendance()
  const notes = access.permissions.includes('lead.create') ? await getMyNotifications() : null
  const requests = access.permissions.includes('dispatch.overtime_waive') ? await getWaivePending() : null
  return (
    <AppShell
      nav={visibleNav(access.permissions)}
      roleLabel={ROLE_LABEL[access.role] ?? access.role}
      userName={access.full_name}
      withSidebar={hasSidebar(access.role)}
      leader={access.is_leader && access.role === 'lai_xe'}
      logout={logoutAction}
      headerSlot={
        <>
          {requests ? <RequestBell count={requests.length} /> : null}
          {notes ? <NotificationBell unread={notes.unread} rows={notes.rows} /> : null}
          {mine ? (
            <CheckinButton
              last={{ kind: mine.lastKind, at: mine.lastAt }}
              skipLocation={mine.skipLocation}
              who={{ fullName: access.full_name, gender: mine.gender }}
            />
          ) : null}
        </>
      }
    >
      {access.permissions.includes('fleet.gps') ? <GpsArrival /> : null}
      {children}
    </AppShell>
  )
}
