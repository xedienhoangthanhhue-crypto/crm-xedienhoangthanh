'use client'

import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { cancelLeadAction } from '../actions'
import { type MyLead, STATUS_LABEL } from '../domain/lead'

const BADGE: Record<MyLead['status'], string> = {
  moi: 'bg-amber-100 text-amber-800',
  da_mua: 'bg-emerald-100 text-emerald-800',
  huy: 'bg-slate-100 text-slate-500',
  het_han: 'bg-slate-100 text-slate-500',
}

/** "Khách tôi tư vấn hôm nay". CTV thấy SĐT đầy đủ của khách mình; được huỷ khi còn "Chưa tới quầy". */
export function LeadList({ leads }: { leads: MyLead[] }) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [confirm, setConfirm] = useState<MyLead | null>(null)

  function cancel(l: MyLead) {
    start(async () => {
      const res = await safeAction(cancelLeadAction(l.id))
      setConfirm(null)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast('Đã hủy khách')
      router.refresh()
    })
  }

  return (
    <div className="bg-white rounded-2xl border border-slate-200 overflow-hidden">
      <div className="px-4 py-2.5 border-b border-slate-200 bg-slate-50 text-sm font-bold text-slate-900">
        Khách tôi tư vấn hôm nay ({leads.length})
      </div>
      <div className="divide-y divide-slate-100">
        {leads.length === 0 && (
          <div className="p-4 text-center text-xs text-slate-500">Hôm nay chưa ghi khách nào.</div>
        )}
        {leads.map((l) => (
          <div key={l.id} className="p-3 text-xs flex items-start gap-3">
            <div className="flex-1 min-w-0">
              <div className="font-bold text-sm text-slate-900">
                {l.customerName || 'Khách'} · <span className="font-mono">{l.phone}</span>
              </div>
              <div className="text-slate-600">
                {formatTimeDate(l.createdAt).slice(0, 5)} · {l.guests} khách · {l.routeName}
                {l.note ? ` · ${l.note}` : ''}
              </div>
              {l.status === 'da_mua' && (
                <div className="text-emerald-700 font-semibold">
                  Mã đơn {l.orderCode}
                  {l.vehicles ? ` · ${l.vehicles} xe` : ''}
                </div>
              )}
            </div>
            <div className="flex flex-col items-end gap-1.5">
              <span className={`px-2 py-0.5 rounded-full font-bold ${BADGE[l.status]}`}>
                {STATUS_LABEL[l.status]}
              </span>
              {l.status === 'moi' && (
                <button
                  type="button"
                  onClick={() => setConfirm(l)}
                  className="px-2 py-1 rounded-lg border border-rose-300 text-rose-700 font-semibold"
                >
                  Hủy
                </button>
              )}
            </div>
          </div>
        ))}
      </div>

      <Modal
        open={confirm !== null}
        onClose={() => setConfirm(null)}
        title="Hủy khách này?"
        subtitle="Quầy sẽ không còn thấy khách này nữa"
      >
        {confirm && (
          <div className="space-y-3 text-sm">
            <p>
              {confirm.customerName || 'Khách'} · {confirm.phone} · {confirm.guests} khách
            </p>
            <div className="flex gap-2">
              <button
                type="button"
                disabled={pending}
                onClick={() => cancel(confirm)}
                className="flex-1 py-2.5 rounded-xl bg-rose-600 text-white font-bold disabled:opacity-60"
              >
                Hủy khách
              </button>
              <button
                type="button"
                onClick={() => setConfirm(null)}
                className="flex-1 py-2.5 rounded-xl border border-slate-300 font-semibold"
              >
                Giữ lại
              </button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
