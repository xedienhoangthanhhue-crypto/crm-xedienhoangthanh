import { CounterRequests } from '@/features/dispatch'
import { getWaiveCandidates, getWaiveRequests } from '@/features/dispatch/server'
import { requireView } from '@/features/shell'

export default async function XinDuyetPage() {
  await requireView('ask')
  const [unsent, requests] = await Promise.all([getWaiveCandidates(), getWaiveRequests(7)])
  return <CounterRequests unsent={unsent} requests={requests} />
}
