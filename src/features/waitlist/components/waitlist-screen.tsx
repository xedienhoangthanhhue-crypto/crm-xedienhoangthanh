'use client'

import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { LeadAutoMatch, type LeadMatch } from '@/features/leads'
import { safeAction } from '@/shared/errors'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { addWaitAction, callWaitAction, closeWaitAction } from '../actions'
import {
  carsNeeded,
  holdSecondsLeft,
  suggestCalls,
  type WaitData,
  type WaitGroup,
  type WaitRow,
  waitedMinutes,
  waitGroups,
} from '../domain/waitlist'
import { QueueLookup } from './queue-lookup'

const field = 'px-3 py-2 rounded-lg border border-slate-300'

export function WaitlistScreen({ data, canManage = true }: { data: WaitData; canManage?: boolean }) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [phone, setPhone] = useState('')
  const [guests, setGuests] = useState('2')
  const [name, setName] = useState('')
  const [foreign, setForeign] = useState(false)
  const [registered, setRegistered] = useState<number | null>(null)
  const [called, setCalled] = useState<{ seq: number; phone: string } | null>(null)
  const [closing, setClosing] = useState<{ row: WaitRow; kind: 'bo_qua' | 'huy' } | null>(null)
  const [why, setWhy] = useState('')
  useLiveRefresh(20000, { pulse: false })

  const suggest = suggestCalls(data.freeCars, data.rows)
  // Khách CTV đã đăng ký: điền sẵn số khách và tên (quầy vẫn sửa được)
  const fillFromLead = (m: LeadMatch | null) => {
    if (!m) return
    setGuests(String(m.guests))
    setName((n) => n || m.customerName)
  }
  const groups = waitGroups(data.rows)
  const waiting = data.rows.filter((r) => r.status === 'cho')

  const add = () =>
    start(async () => {
      // Khách nước ngoài: nếu quầy lỡ gõ chữ vào ô SĐT (VD "2 khách áo đỏ") thì coi đó là ghi chú nhận diện, không báo lỗi
      const phoneLooksReal = /^\+?[\d\s.()-]{6,20}$/.test(phone.trim())
      const asNote = foreign && phone.trim() !== '' && !phoneLooksReal
      const res = await safeAction(
        addWaitAction({
          phone: asNote ? undefined : phone || undefined,
          foreign,
          guests: Number(guests),
          name: [name.trim(), asNote ? phone.trim() : ''].filter(Boolean).join(' · ') || undefined,
        }),
      )
      if (!res.ok) return toast(res.error, 'error')
      setRegistered(res.data.seq)
      setPhone('')
      setName('')
      setForeign(false)
      setGuests('2')
      router.refresh()
    })

  const call = (r: WaitRow) =>
    start(async () => {
      const res = await safeAction(callWaitAction(r.id))
      if (!res.ok) return toast(res.error, 'error')
      setCalled({ seq: r.seq, phone: res.data.phone })
      router.refresh()
    })

  const confirmClose = () => {
    if (!closing) return
    const { row, kind } = closing
    start(async () => {
      const res = await safeAction(closeWaitAction({ id: row.id, kind, reason: why }))
      if (!res.ok) return toast(res.error, 'error')
      toast(
        kind === 'huy' ? `Đã hủy số ${row.seq}` : `Đã bỏ qua số ${row.seq}, chuyển sang người kế`,
        'success',
      )
      setClosing(null)
      setWhy('')
      router.refresh()
    })
  }

  return (
    <div className="grid grid-cols-1 lg:grid-cols-3 gap-4 max-w-5xl">
      {canManage && (
        <section className="bg-white rounded-xl border border-slate-200 p-4 space-y-3 lg:col-span-1 h-fit">
          <h2 className="font-extrabold text-slate-900">Đăng ký chờ</h2>
          <p className="text-xs text-slate-500">
            Dùng khi hết xe. Khách đăng ký trước, xe về thì gọi khách mua vé.
          </p>
          <label className="flex items-center gap-2 text-sm font-bold text-slate-700">
            <input
              type="checkbox"
              checked={foreign}
              onChange={(e) => setForeign(e.target.checked)}
              className="size-5"
            />
            🌍 Khách nước ngoài (không cần SĐT)
          </label>
          {foreign ? (
            <>
              <label className="block text-xs font-bold text-slate-600">
                Tên hoặc đặc điểm khách (để quầy nhận ra)
                <input
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  placeholder={foreign ? 'VD: 2 khách áo đỏ' : ''}
                  className={`${field} w-full mt-1 text-base`}
                />
              </label>
              <label className="block text-xs font-bold text-slate-600">
                Số khách
                <input
                  inputMode="numeric"
                  value={guests}
                  onChange={(e) => setGuests(e.target.value.replace(/\D/g, ''))}
                  className={`${field} w-full mt-1 text-base`}
                />
                <span className="font-normal text-slate-500">Cần {carsNeeded(Number(guests) || 1)} xe</span>
              </label>
              <label className="block text-xs font-bold text-slate-600">
                {foreign ? 'SĐT / WhatsApp (nếu có, không bắt buộc)' : 'Số điện thoại'}
                <input
                  inputMode="tel"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  placeholder={foreign ? '+44 7911 …' : '0905 …'}
                  className={`${field} w-full mt-1 text-base`}
                />
              </label>
              <LeadAutoMatch phone={phone} onMatch={fillFromLead} />
            </>
          ) : (
            <>
              <label className="block text-xs font-bold text-slate-600">
                {foreign ? 'SĐT / WhatsApp (nếu có, không bắt buộc)' : 'Số điện thoại'}
                <input
                  inputMode="tel"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value)}
                  placeholder={foreign ? '+44 7911 …' : '0905 …'}
                  className={`${field} w-full mt-1 text-base`}
                />
              </label>
              <LeadAutoMatch phone={phone} onMatch={fillFromLead} />
              <label className="block text-xs font-bold text-slate-600">
                Số khách
                <input
                  inputMode="numeric"
                  value={guests}
                  onChange={(e) => setGuests(e.target.value.replace(/\D/g, ''))}
                  className={`${field} w-full mt-1 text-base`}
                />
                <span className="font-normal text-slate-500">Cần {carsNeeded(Number(guests) || 1)} xe</span>
              </label>
              <label className="block text-xs font-bold text-slate-600">
                Tên khách (không bắt buộc)
                <input
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  placeholder={foreign ? 'VD: 2 khách áo đỏ' : ''}
                  className={`${field} w-full mt-1 text-base`}
                />
              </label>
            </>
          )}
          <button
            type="button"
            disabled={pending}
            onClick={add}
            className="w-full py-3 rounded-xl bg-amber-500 hover:bg-amber-600 text-white font-extrabold disabled:opacity-60"
          >
            ĐĂNG KÝ CHỜ
          </button>
        </section>
      )}

      <section className={canManage ? 'lg:col-span-2 space-y-3' : 'lg:col-span-3 space-y-3'}>
        <QueueLookup data={data} />
        <div
          className={`rounded-xl border p-3 text-sm font-semibold ${
            suggest.length > 0
              ? 'bg-emerald-50 border-emerald-300 text-emerald-900'
              : 'bg-slate-50 border-slate-200 text-slate-600'
          }`}
        >
          {suggest.length > 0
            ? `Có ${data.freeCars} xe sẵn sàng. Gọi khách số ${suggest.map((s) => `#${s}`).join(', ')}.`
            : data.freeCars > 0
              ? `Có ${data.freeCars} xe sẵn sàng nhưng người đứng đầu cần nhiều xe hơn.`
              : 'Hiện chưa có xe trống. Khách đăng ký sẽ được gọi theo thứ tự khi xe về.'}
        </div>

        {data.rows.length === 0 ? (
          <div className="bg-white rounded-xl border border-slate-200 p-6 text-sm text-slate-500 text-center">
            Chưa có khách nào đăng ký chờ.
          </div>
        ) : (
          data.rows.map((r) => (
            <Row
              key={r.id}
              r={r}
              group={r.groupId ? (groups.get(r.groupId) ?? null) : null}
              now={data.now}
              suggested={suggest.includes(r.seq)}
              busy={pending}
              canManage={canManage}
              onCall={() => call(r)}
              onClose={(kind) => {
                setWhy('')
                setClosing({ row: r, kind })
              }}
            />
          ))
        )}
        {waiting.length > 0 && (
          <p className="text-xs text-slate-500">
            Đang chờ {waiting.length} khách. Bấm “Gọi” để xem số điện thoại đầy đủ (hệ thống ghi nhật ký).
          </p>
        )}
      </section>

      <Modal open={registered !== null} onClose={() => setRegistered(null)} title="Đã đăng ký chờ">
        <div className="space-y-3 text-center">
          <div className="text-sm text-slate-600">
            Khách đang đứng thứ (số tự dồn lên khi người trước đã đi). Khách quét QR trên tivi rồi gõ số điện
            thoại để xem lượt:
          </div>
          <div className="text-8xl font-extrabold text-amber-600 leading-none">{registered}</div>
          <button
            type="button"
            onClick={() => setRegistered(null)}
            className="w-full py-3 rounded-xl bg-amber-500 text-white font-extrabold"
          >
            Đã báo khách
          </button>
        </div>
      </Modal>

      <Modal
        open={called !== null}
        onClose={() => setCalled(null)}
        title={`Gọi khách số ${called?.seq ?? ''}`}
      >
        <div className="space-y-3 text-center">
          <div className="text-3xl font-extrabold tracking-wide">{called?.phone || 'Khách không có SĐT'}</div>
          <p className="text-xs text-slate-500">
            Giữ chỗ 10 phút. Khách tới thì bấm “Bán vé” ở dòng của khách.
          </p>
          {called?.phone ? (
            <a
              href={`tel:${called.phone}`}
              className="block py-3 rounded-xl bg-emerald-600 text-white font-extrabold"
            >
              📞 Gọi ngay
            </a>
          ) : (
            <p className="text-sm text-slate-600">
              Mời khách trực tiếp ở bến, gọi tên hoặc số thứ tự {called?.seq}.
            </p>
          )}
          <button
            type="button"
            onClick={() => setCalled(null)}
            className="w-full py-2 rounded-xl border border-slate-300 font-semibold"
          >
            Đóng
          </button>
        </div>
      </Modal>

      <Modal
        open={closing !== null}
        onClose={() => setClosing(null)}
        title={
          closing?.kind === 'huy' ? `Hủy khách số ${closing?.row.seq}` : `Bỏ qua khách số ${closing?.row.seq}`
        }
      >
        <div className="space-y-3">
          <input
            value={why}
            onChange={(e) => setWhy(e.target.value)}
            placeholder={
              closing?.kind === 'huy'
                ? 'Lý do hủy (VD: khách đổi ý)'
                : 'Lý do bỏ qua (VD: gọi không nghe máy)'
            }
            className={`${field} w-full`}
          />
          <div className="flex gap-2">
            <button
              type="button"
              onClick={() => setClosing(null)}
              className="flex-1 py-2 rounded-xl border border-slate-300 font-semibold"
            >
              Thôi
            </button>
            <button
              type="button"
              disabled={pending || why.trim().length < 3}
              onClick={confirmClose}
              className="flex-1 py-2 rounded-xl bg-rose-600 text-white font-bold disabled:opacity-50"
            >
              Xác nhận
            </button>
          </div>
        </div>
      </Modal>
    </div>
  )
}

function Row({
  r,
  group,
  now,
  suggested,
  busy,
  canManage,
  onCall,
  onClose,
}: {
  r: WaitRow
  group: WaitGroup | null
  now: string
  suggested: boolean
  busy: boolean
  canManage: boolean
  onCall: () => void
  onClose: (kind: 'bo_qua' | 'huy') => void
}) {
  const mins = waitedMinutes(r.createdAt, now)
  const hold = holdSecondsLeft(r.holdUntil, now)
  const isCalled = r.status === 'da_goi'
  return (
    <div
      className={`rounded-xl border p-3 ${isCalled ? 'bg-amber-300' : (group?.color.card ?? 'bg-white')} ${
        isCalled
          ? 'border-amber-500 ring-2 ring-amber-400'
          : suggested
            ? 'border-emerald-400'
            : 'border-slate-200'
      }`}
    >
      <div className="flex items-start gap-3">
        <div
          className={`shrink-0 size-12 rounded-lg font-extrabold text-xl flex items-center justify-center ${isCalled ? 'bg-slate-900 text-amber-300' : 'bg-amber-100 text-amber-900'}`}
        >
          {r.seq}
        </div>
        <div className="flex-1 min-w-0">
          <div className="text-lg font-extrabold text-slate-900">
            {r.phone
              ? `📞 ${r.phone}`
              : r.isForeign
                ? `🌍 Khách nước ngoài${r.name ? ` · ${r.name}` : ''}`
                : '📞 Chưa có SĐT'}
          </div>
          <div className="text-xs text-slate-600 flex flex-wrap gap-x-3 gap-y-0.5 mt-0.5">
            <span
              className={
                mins >= 10
                  ? 'text-rose-600 font-bold'
                  : mins >= 5
                    ? 'text-amber-600 font-bold'
                    : 'text-emerald-700 font-bold'
              }
            >
              ⏱ Chờ {mins} phút
            </span>
            {group && (
              <span className={`px-1.5 rounded font-extrabold ${group.color.badge}`}>
                Đoàn {group.letter} · xe {r.groupSeq}/{r.groupSize}
              </span>
            )}
            <span>{r.guests} khách</span>
            <span className="font-bold">{carsNeeded(r.guests)} xe</span>
            {r.name && r.phone && <span>{r.name}</span>}
            {r.routeName && <span className="font-semibold text-imperial-700">🎫 {r.routeName}</span>}
            {r.ctvName && <span className="font-semibold text-emerald-700">🤝 CTV {r.ctvName}</span>}
            {isCalled &&
              (hold > 0 ? (
                <span className="text-slate-900 font-extrabold">
                  Đã gọi, giữ chỗ còn {Math.ceil(hold / 60)} phút
                </span>
              ) : (
                <span className="text-rose-600 font-bold">Hết giờ giữ chỗ — gọi lại hoặc bỏ qua</span>
              ))}
            {suggested && !isCalled && (
              <span className="text-emerald-700 font-bold">Tới lượt, gọi được rồi</span>
            )}
          </div>
        </div>
      </div>
      {canManage && (
        <div className="flex flex-wrap gap-2 mt-3">
          {!isCalled && (
            <button
              type="button"
              disabled={busy}
              onClick={onCall}
              className="px-3 py-2 rounded-lg bg-sky-600 text-white font-bold text-sm disabled:opacity-60"
            >
              📞 Gọi
            </button>
          )}
          {isCalled && (
            <button
              type="button"
              disabled={busy}
              onClick={onCall}
              className="px-3 py-2 rounded-lg border border-sky-400 text-sky-700 font-bold text-sm disabled:opacity-60"
            >
              Xem số lại
            </button>
          )}
          <Link
            href={`/ban-nhanh?cho=${r.id}`}
            className="px-3 py-2 rounded-lg bg-emerald-600 text-white font-bold text-sm"
          >
            🎫 Bán vé
          </Link>
          <button
            type="button"
            onClick={() => onClose('bo_qua')}
            className="px-3 py-2 rounded-lg border border-slate-300 font-semibold text-sm"
          >
            Bỏ qua
          </button>
          <button
            type="button"
            onClick={() => onClose('huy')}
            className="px-3 py-2 rounded-lg border border-rose-300 text-rose-700 font-semibold text-sm"
          >
            Hủy
          </button>
        </div>
      )}
    </div>
  )
}
