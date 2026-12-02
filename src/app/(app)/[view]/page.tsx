import { notFound } from 'next/navigation'
import { requireView, VIEW_META, viewKeyFromPath } from '@/features/shell'
import { vi } from '@/shared/i18n/vi'

/** Khung chung cho các màn; từng module (M02…M13) thay bằng trang riêng cùng đường dẫn. */
export default async function ViewPage({ params }: { params: Promise<{ view: string }> }) {
  const { view } = await params
  const key = viewKeyFromPath(`/${view}`)
  if (!key) notFound()
  await requireView(key)
  return (
    <section className="bg-white rounded-xl border border-slate-200 p-6 text-sm text-slate-600">
      <h3 className="font-bold text-slate-900 mb-1">{VIEW_META[key].title}</h3>
      <p>{vi.shell.comingSoon}</p>
    </section>
  )
}
