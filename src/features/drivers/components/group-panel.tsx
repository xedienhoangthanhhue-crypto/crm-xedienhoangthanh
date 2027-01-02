'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useToast } from '@/shared/ui/toast'
import { groupAnswerAction, groupInviteAction } from '../actions'
import { OUTGOING_LABEL, type GroupPanel as Panel, teamStatus, toggleCandidate } from '../domain/group-panel'

const btn = 'rounded-xl font-extrabold py-3 disabled:opacity-60'

/**
 * Đoàn nhiều xe (chủ chốt 15/12/2026): vẫn mỗi xe một vé. Lái xe quét đầu tiên chọn các lái xe đi cùng;
 * người được mời bấm ĐỒNG Ý thì vé còn lại mới gắn vào xe của họ. Mọi kiểm tra nằm ở máy chủ.
 */
export function GroupPanel({ panel }: { panel: Panel }) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const [picked, setPicked] = useState<string[]>([])
  const pick = panel.pick
  const team = teamStatus(panel.team)

  function invite() {
    start(async () => {
      const res = await safeAction(groupInviteAction(picked))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      setPicked([])
      toast(`Đã gửi lời mời cho ${res.data.invited} lái xe. Chờ họ bấm đồng ý`)
    })
  }

  function answer(id: number, accept: boolean) {
    start(async () => {
      const res = await safeAction(groupAnswerAction({ id, accept }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      const r = res.data.result
      if (r === 'accepted') toast('Đã nhận chuyến đoàn. Giờ tính chung với xe mời, chúc chạy an toàn!')
      else if (r === 'declined') toast('Đã từ chối lời mời')
      else if (r === 'full') toast('Đoàn này đã đủ xe rồi', 'warning')
      else toast('Lời mời đã hết hạn', 'warning')
    })
  }

  if (!pick && !team && panel.incoming.length === 0) return null

  return (
    <div className="space-y-3">
      {panel.incoming.map((i) => (
        <div
          key={i.id}
          role="alert"
          className="rounded-2xl border-2 border-violet-500 bg-violet-50 p-4 space-y-2"
        >
          <div className="text-lg font-extrabold text-violet-900">🚗 Mời chạy đoàn cùng</div>
          <div className="text-sm text-slate-800">
            <strong>{i.fromName}</strong> mời bạn chạy cùng đoàn{i.routeName ? ` (${i.routeName})` : ''}. Đồng
            ý thì xe của bạn nhận một vé của đoàn. Giờ tính chung cả đoàn, từ lúc xe đầu quét vé.
          </div>
          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              disabled={pending}
              onClick={() => answer(i.id, true)}
              className={`${btn} bg-violet-600 text-white`}
            >
              ✅ ĐỒNG Ý
            </button>
            <button
              type="button"
              disabled={pending}
              onClick={() => answer(i.id, false)}
              className={`${btn} border-2 border-slate-300 bg-white`}
            >
              Không đi
            </button>
          </div>
        </div>
      ))}

      {team && (
        <p
          role="status"
          className={`rounded-2xl border-2 p-3 font-bold ${
            team.full
              ? 'border-emerald-500 bg-emerald-50 text-emerald-900'
              : 'border-amber-500 bg-amber-50 text-amber-900'
          }`}
        >
          {team.full ? '✅' : '⚠'} {team.text}
        </p>
      )}

      {pick && (
        <div className="rounded-2xl border-2 border-violet-400 bg-white p-4 space-y-3">
          <div className="text-base font-extrabold text-violet-900">
            👥 Đoàn còn thiếu {pick.remaining} xe — mời lái xe đi cùng
          </div>
          {pick.free > 0 ? (
            <>
              <p className="text-xs text-slate-600">
                Chọn tối đa {pick.free} lái xe đang rảnh. Họ bấm đồng ý thì xe họ nhận vé của đoàn.
              </p>
              {pick.candidates.length === 0 ? (
                <p className="text-sm font-semibold text-slate-500">Hiện không có lái xe nào đang rảnh.</p>
              ) : (
                <ul className="grid grid-cols-1 gap-2">
                  {pick.candidates.map((c) => {
                    const on = picked.includes(c.code)
                    return (
                      <li key={c.code}>
                        <button
                          type="button"
                          aria-pressed={on}
                          onClick={() => setPicked((p) => toggleCandidate(p, c.code, pick.free))}
                          className={`w-full flex items-center gap-3 rounded-xl border-2 px-3 py-3 text-left font-bold ${
                            on ? 'border-violet-600 bg-violet-100' : 'border-slate-200 bg-white'
                          }`}
                        >
                          <span className="text-xl">{on ? '☑' : '☐'}</span>
                          <span className="flex-1">{c.name}</span>
                          <span className="rounded-lg bg-slate-800 px-2 py-0.5 text-sm text-white">
                            Xe {c.car}
                          </span>
                        </button>
                      </li>
                    )
                  })}
                </ul>
              )}
              <button
                type="button"
                disabled={pending || picked.length === 0}
                onClick={invite}
                className={`${btn} w-full bg-violet-600 text-white`}
              >
                GỬI LỜI MỜI ({picked.length}/{pick.free})
              </button>
            </>
          ) : (
            <p className="text-sm font-semibold text-slate-600">
              Đã mời đủ số xe còn thiếu, chờ các lái xe trả lời.
            </p>
          )}
        </div>
      )}

      {panel.outgoing.length > 0 && (
        <ul className="rounded-2xl border border-slate-200 bg-slate-50 p-3 text-sm space-y-1">
          {panel.outgoing.map((o) => (
            <li key={o.id} className="flex justify-between gap-2">
              <span className="font-semibold">{o.toName}</span>
              <span
                className={
                  o.status === 'accepted'
                    ? 'font-bold text-emerald-700'
                    : o.status === 'pending'
                      ? 'text-slate-600'
                      : 'font-bold text-rose-700'
                }
              >
                {OUTGOING_LABEL[o.status]}
              </span>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
