import { StaffRequests } from '@/features/dispatch'
import { getWaivePending, getWaiveRequests } from '@/features/dispatch/server'
import { requireView } from '@/features/shell'

export default async function YeuCauNhanVienPage() {
  await requireView('requests')
  const [pending, requests] = await Promise.all([getWaivePending(), getWaiveRequests(7)])
  return <StaffRequests pending={pending} answered={requests.filter((r) => r.status !== 'cho_duyet')} />
}
