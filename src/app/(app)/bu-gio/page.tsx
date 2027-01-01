import { getOvertimeData, OvertimeScreen } from '@/features/sales'
import { requireView } from '@/features/shell'

export default async function BuGioPage() {
  const access = await requireView('overtime')
  const data = await getOvertimeData()
  return <OvertimeScreen data={data} canAsk={access.permissions.includes('dispatch.overtime_request')} />
}
