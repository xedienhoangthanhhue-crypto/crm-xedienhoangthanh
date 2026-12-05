import { notFound, redirect } from 'next/navigation'
import { ExpenseVoucher } from '@/features/finance'
import { getExpense } from '@/features/finance/server'
import { getAccess } from '@/features/shell'

/** Trang in phiếu chi: kiểm quyền, đọc từ máy chủ. */
export default async function InPhieuChiPage({
  params,
  searchParams,
}: {
  params: Promise<{ code: string }>
  searchParams: Promise<{ print?: string }>
}) {
  const access = await getAccess()
  if (!access) redirect('/')
  const p = access.permissions
  if (!p.includes('finance.reconcile') && !p.includes('finance.mark_paid') && !p.includes('expense.create'))
    notFound()
  const { code } = await params
  const { print } = await searchParams
  const expense = await getExpense(decodeURIComponent(code))
  if (!expense) notFound()
  return <ExpenseVoucher expense={expense} autoPrint={print === '1'} />
}
