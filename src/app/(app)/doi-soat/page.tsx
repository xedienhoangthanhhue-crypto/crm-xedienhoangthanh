import { FinanceScreen } from '@/features/finance'
import { getFinanceDay } from '@/features/finance/server'
import { requireView } from '@/features/shell'

export default async function DoiSoatPage({ searchParams }: { searchParams: Promise<{ day?: string }> }) {
  const access = await requireView('finance')
  const has = (k: string) => access.permissions.includes(k)
  const { day } = await searchParams
  const data = await getFinanceDay(day)
  if (!data) {
    return (
      <p role="alert" className="p-4 text-sm font-semibold text-rose-700">
        Không tải được số liệu đối soát. Kiểm tra mạng rồi tải lại trang.
      </p>
    )
  }
  return (
    <FinanceScreen
      data={data}
      canReconcile={has('finance.reconcile') || has('finance.reconcile_own')}
      canReconcileAll={has('finance.reconcile')}
      canCreateExpense={has('expense.create')}
      canEditExpense={has('expense.edit')}
      canDeleteExpense={has('expense.delete')}
      canClose={has('finance.mark_paid')}
      canReopen={has('finance.edit_money')}
    />
  )
}
