import { requireView } from '@/features/shell'
import { WaitlistScreen } from '@/features/waitlist'
import { getWaitlist } from '@/features/waitlist/server'

export default async function HangChoPage() {
  await requireView('waitlist')
  const data = await getWaitlist()
  return <WaitlistScreen data={data} />
}
