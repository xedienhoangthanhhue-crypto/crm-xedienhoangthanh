'use client'

import { useRouter } from 'next/navigation'
import { presetRange } from '../domain/reports'

export type ReportTab = 'overview' | 'report' | 'counter'

/** Ba thẻ của trang Tổng quan: Tổng quan · Báo cáo · Báo cáo quầy vé. */
export function ReportTabs({
  tab,
  today,
  canReport,
  canCounter,
}: {
  tab: ReportTab
  today: string
  canReport: boolean
  canCounter: boolean
}) {
  const router = useRouter()
  const cls = (on: boolean) =>
    `px-4 py-2 rounded-lg text-sm font-bold ${on ? 'text-imperial-900 gold-gradient' : 'bg-white border border-slate-300'}`
  return (
    <div className="flex flex-wrap gap-2">
      <button type="button" onClick={() => router.push('/tong-quan')} className={cls(tab === 'overview')}>
        Tổng quan
      </button>
      {canReport && (
        <button
          type="button"
          onClick={() => {
            const r = presetRange('month', today)
            router.push(`/tong-quan?tab=report&from=${r.from}&to=${r.to}`)
          }}
          className={cls(tab === 'report')}
        >
          Báo cáo
        </button>
      )}
      {canCounter && (
        <button
          type="button"
          onClick={() => router.push(`/tong-quan?tab=counter&from=${today}&to=${today}`)}
          className={cls(tab === 'counter')}
        >
          Báo cáo quầy vé
        </button>
      )}
    </div>
  )
}
