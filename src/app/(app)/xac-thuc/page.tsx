import { MfaPanel } from '@/features/auth'
import { getMfaState } from '@/features/auth/server'

export const dynamic = 'force-dynamic'

export default async function Page() {
  const state = await getMfaState()
  return <MfaPanel factorId={state.factorId} verified={state.verified} />
}
