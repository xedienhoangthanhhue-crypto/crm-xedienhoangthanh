import { LuotScreen } from '@/features/tv'
import { getTvBoard } from '@/features/tv/server'

export const dynamic = 'force-dynamic'

export default async function LuotPage() {
  return <LuotScreen data={await getTvBoard()} />
}
