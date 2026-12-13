import { requireView } from '@/features/shell'
import { WaitlistScreen } from '@/features/waitlist'
import { getWaitlist } from '@/features/waitlist/server'

export default async function HangChoPage() {
  const access = await requireView('waitlist')
  const data = await getWaitlist()
  return <WaitlistScreen data={data} canManage={access.permissions.includes('waitlist.manage')} />
}
