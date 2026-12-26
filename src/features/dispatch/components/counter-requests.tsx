'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { type ReactNode, useRef, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { askCancelOvertimeAction, withdrawCancelAction } from '../actions'
import type { WaiveCandidate, WaiveRequest } from '../domain/dispatch'
import { WAIVE_APPROVER } from '../domain/waive-reason'
import { AskCancelForm } from './ask-cancel-form'

function Column({
  title,
  hint,
  count,
  tone,
  children,
}: {
  title: string
  hint: string
  count: number
  tone: string
  children: ReactNode
}) {
  return (
    <section className={`rounded-xl border-2 p-3 ${tone}`}>
      <h3 className="flex items-center justify-between gap-2 text-sm font-extrabold text-slate-900">
        {title}
        <span className="min-w-7 px-2 py-0.5 rounded-full bg-white text-center">{count}</span>
      </h3>
      <p className="mb-3 text-xs text-slate-600">{hint}</p>
      <div className="space-y-2">
        {count === 0 ? (
          <p className="p-3 rounded-lg bg-white/70 text-xs text-slate-500">Không có.</p>
        ) : (
          children
        )}
      </div>
    </section>
  )
}

const Head = ({
  r,
}: {
  r: { cars: string; code: string; minutes: number; amount: number; drivers: string }
}) => (
  <>
    <div className="text-base font-extrabold text-slate-900">
      Xe {r.cars || '—'} · {formatVnd(r.amount)}
    </div>
    <div>
      Trễ {r.minutes} phút{r.drivers ? ` · ${r.drivers}` : ''}
    </div>
    <div>{r.code}</div>
  </>
)
const card = 'p-3 rounded-lg border border-slate-200 bg-white text-xs text-slate-600'

/**
 * Màn "Yêu cầu anh Thạnh duyệt" của quầy (chủ chốt 26/12/2026): chưa gửi → đã gửi, chờ duyệt → đã trả lời.
 * Quầy chỉ xin, không tự hủy; tự tải lại mỗi 15 giây nên thấy câu trả lời mà không phải bấm gì.
 */
export function CounterRequests({
  unsent,
  requests,
}: {
  unsent: WaiveCandidate[]
  requests: WaiveRequest[]
}) {
  useLiveRefresh(15000)
  const toast = useToast()
  const router = useRouter()
  const [pending, start] = useTransition()
  const [target, setTarget] = useState<WaiveCandidate | null>(null)
  const [error, setError] = useState('')
  const busy = useRef(false)
  const waiting = requests.filter((r) => r.status === 'cho_duyet')
  const answered = requests.filter((r) => r.status !== 'cho_duyet')

  function run(job: () => Promise<void>) {
    if (busy.current) return
    busy.current = true
    start(async () => {
      try {
        await job()
        router.refresh()
      } finally {
        busy.current = false
      }
    })
  }

  const send = (reason: string) =>
    run(async () => {
      if (!target) return
      setError('')
      const res = await safeAction(askCancelOvertimeAction({ code: target.code, reason }))
      if (!res.ok) {
        setError(res.error)
        return
      }
      setTarget(null)
      toast(
        res.data.applied ? `Đã hủy bù giờ xe ${target.cars}` : `Đã gửi ${WAIVE_APPROVER}, chờ trả lời`,
        res.data.applied ? 'success' : 'warning',
      )
    })

  const withdraw = (r: WaiveRequest) =>
    run(async () => {
      const res = await safeAction(withdrawCancelAction({ code: r.code }))
      if (res.ok) toast(`Đã rút yêu cầu xe ${r.cars}. Nhớ thu tiền bù giờ ở Bán nhanh`, 'warning')
      else toast(res.error, 'error')
    })

  return (
    <div className="grid grid-cols-1 lg:grid-cols-3 gap-4 items-start">
      <Column
        title="① Chưa gửi"
        hint="Xe trễ giờ hôm nay, chưa thu tiền."
        count={unsent.length}
        tone="border-slate-300 bg-slate-100"
      >
        {unsent.map((r) => (
          <div key={r.code} className={card}>
            <Head r={r} />
            {r.endedAt && <div>Trả khách {formatTimeDate(r.endedAt)}</div>}
            <div className="mt-2 grid grid-cols-2 gap-2">
              <Link
                href="/ban-nhanh"
                className="grid place-items-center min-h-11 px-2 rounded-lg bg-emerald-600 text-white text-center font-bold"
              >
                Thu tiền
              </Link>
              <button
                type="button"
                disabled={pending}
                onClick={() => {
                  setError('')
                  setTarget(r)
                }}
                className="min-h-11 px-2 rounded-lg border-2 border-amber-500 bg-white text-amber-900 font-bold disabled:opacity-60"
              >
                🙏 Xin hủy
              </button>
            </div>
          </div>
        ))}
      </Column>
      <Column
        title="② Đã gửi, chờ duyệt"
        hint={`${WAIVE_APPROVER.replace(/^a/, 'A')} chưa trả lời. Còn chờ thì chưa thu, chưa chốt ca được.`}
        count={waiting.length}
        tone="border-amber-400 bg-amber-50"
      >
        {waiting.map((r) => (
          <div key={r.code} className={card}>
            <Head r={r} />
            <div className="mt-1 text-slate-900">Lý do: {r.reason}</div>
            <div>
              {r.by || '—'} gửi{r.requestedAt ? ` lúc ${formatTimeDate(r.requestedAt)}` : ''}
            </div>
            <button
              type="button"
              disabled={pending}
              onClick={() => withdraw(r)}
              className="mt-2 w-full min-h-11 px-2 rounded-lg border-2 border-slate-300 bg-white text-slate-700 font-bold disabled:opacity-60"
            >
              Khách trả tiền, rút yêu cầu
            </button>
          </div>
        ))}
      </Column>
      <Column
        title="③ Đã trả lời"
        hint="Trong 7 ngày gần đây."
        count={answered.length}
        tone="border-emerald-400 bg-emerald-50"
      >
        {answered.map((r) => {
          const yes = r.status === 'da_duyet'
          return (
            <div key={r.code} className={card}>
              <div className={`mb-1 text-sm font-extrabold ${yes ? 'text-emerald-700' : 'text-rose-700'}`}>
                {yes ? '✅ Đồng ý hủy, không thu' : '✕ Không đồng ý, thu đủ'}
              </div>
              <Head r={r} />
              <div className="mt-1 text-slate-900">Lý do xin: {r.reason}</div>
              {!yes && r.note && <div className="text-slate-900">Trả lời: {r.note}</div>}
              <div>
                {r.decidedBy || '—'} trả lời{r.decidedAt ? ` lúc ${formatTimeDate(r.decidedAt)}` : ''}
              </div>
            </div>
          )
        })}
      </Column>
      <Modal
        open={target !== null}
        onClose={() => setTarget(null)}
        title={`Xin hủy bù giờ · ${target?.code ?? ''}`}
        size="max-w-md"
      >
        {target && (
          <AskCancelForm
            key={target.code}
            target={target}
            pending={pending}
            error={error}
            onSend={send}
            onBack={() => setTarget(null)}
            backLabel="Thôi, không gửi"
          />
        )}
      </Modal>
    </div>
  )
}
