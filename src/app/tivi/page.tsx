import { TvScreen } from '@/features/tv'
import { getTvBoard } from '@/features/tv/server'

export const dynamic = 'force-dynamic'

export default async function TiviPage() {
  return <TvScreen data={await getTvBoard()} />
}
