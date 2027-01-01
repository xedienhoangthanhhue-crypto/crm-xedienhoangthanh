'use client'

import { useRouter } from 'next/navigation'
import { useCallback, useEffect, useRef, useState, useTransition } from 'react'
import { LeadAutoMatch, LeadLookup, type LeadMatch } from '@/features/leads'
import type { WaitEntry } from '@/features/waitlist'
import { safeAction } from '@/shared/errors'
import { formatVnd } from '@/shared/lib/format-vnd'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { duplicateCheckAction, markPrintedAction, sellAction } from '../actions'
import { vietQrUrl } from '../domain/receipt'
import {
  COUNTER_KEY,
  COUNTERS,
  carsFor,
  clampCars,
  clampGuests,
  cleanTax,
  displayTotal,
  isValidTax,
  MAX_CARS,
  type Payment,
  SEATS_PER_CAR,
  SOURCES,
  shortRouteName,
} from '../domain/sale'
import type { QuickSaleData } from '../domain/types'
import type { DuplicateOrder } from '../schemas'
import { OvertimeCollectPanel } from './overtime-collect-panel'

const field = 'px-3 py-2 rounded-lg border border-slate-300'

function groupedSources() {
  const groups = new Map<string, (typeof SOURCES)[number][]>()
  for (const s of SOURCES) groups.set(s.group, [...(groups.get(s.group) ?? []), s])
  return [...groups.entries()]
}

export function QuickSell({
  data,
  canLookupLeads,
  waitEntry,
  leadEntry,
  leadGone = false,
  invoiceLinked = true,
  canCollect = false,
  canAskWaive = false,
}: {
  data: QuickSaleData
  canLookupLeads: boolean
  /** false = chưa nối Viettel: bán vẫn được, hóa đơn làm bù sau */
  invoiceLinked?: boolean
  waitEntry?: WaitEntry | null
  /** Bấm "Bán vé" ở bảng Khách CTV: điền sẵn gói, số xe, CTV */
  leadEntry?: LeadMatch | null
  /** Bấm "Bán vé" nhưng khách vừa được bán / đã vào hàng chờ: báo để quầy không bán nhầm thành khách lẻ */
  leadGone?: boolean
  /** Được thu tiền: hiện ô BÙ GIỜ dưới các gói vé */
  canCollect?: boolean
  /** Được nhắn xin hủy bù giờ khi bất khả kháng (0130) */
  canAskWaive?: boolean
}) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  // Quầy nhập SỐ XE (chủ chốt 19/12/2026); số khách của đơn = số xe × 7 (máy chủ vẫn tính số xe và tiền)
  const initialCars = carsFor(waitEntry?.guests ?? leadEntry?.guests ?? 1)
  const [carCount, setCarCount] = useState(initialCars)
  const [carText, setCarText] = useState(String(initialCars))
  const guests = clampGuests(carCount * SEATS_PER_CAR)
  const [routeCode, setRouteCode] = useState(
    data.routes.find((r) => r.code === (waitEntry?.routeCode ?? leadEntry?.routeCode))?.code ??
      data.routes.find((r) => r.code === 'T02')?.code ??
      data.routes[0]?.code ??
      '',
  )
  const [payment, setPayment] = useState<Payment>('Tiền mặt')
  const [counter, setCounter] = useState<string>(COUNTERS[0].value)
  const [source, setSource] = useState<string>(leadEntry ? 'CTV' : 'Khách tự đến')
  const [ctvCode, setCtvCode] = useState(leadEntry?.ctvCode ?? '')
  const [name, setName] = useState(waitEntry?.name ?? leadEntry?.customerName ?? '')
  const [waitId, setWaitId] = useState<string | null>(waitEntry?.id ?? null)
  const [phone, setPhone] = useState('')
  const [dups, setDups] = useState<DuplicateOrder[]>([])
  const [invOn, setInvOn] = useState(false)
  const [inv, setInv] = useState({ company: '', tax: '', address: '', phone: '', email: '' })
  const [moreOpen, setMoreOpen] = useState(!!waitEntry?.name)
  const [error, setError] = useState('')
  const [lead, setLead] = useState<LeadMatch | null>(leadEntry ?? null)
  const [goneNote, setGoneNote] = useState(leadGone)
  const [qrOpen, setQrOpen] = useState(false)
  // Hộp "Đã in vé chưa?" sau khi bán: các mã vừa bán (0118)
  const [printAsk, setPrintAsk] = useState<string[] | null>(null)
  // Mã chống bấm đúp: giữ nguyên cho tới khi bán thành công (thử lại khi mất mạng vẫn là MỘT đơn).
  const requestId = useRef(crypto.randomUUID())
  const busy = useRef(false)

  // Nhắc trùng khách: cùng SĐT còn đơn hôm nay. Chỉ nhắc, không chặn bán.
  useEffect(() => {
    const digits = phone.replace(/\D/g, '')
    if (digits.length < 9) {
      setDups([])
      return
    }
    let cancelled = false
    const t = setTimeout(async () => {
      const res = await safeAction(duplicateCheckAction({ phone }))
      if (!cancelled && res.ok) setDups(res.data)
    }, 600)
    return () => {
      cancelled = true
      clearTimeout(t)
    }
  }, [phone])

  useEffect(() => {
    const saved = localStorage.getItem(COUNTER_KEY)
    if (saved && COUNTERS.some((c) => c.value === saved)) setCounter(saved)
  }, [])

  // Vé mới / vé vừa quét: có tín hiệu báo ngay. Việc khác (trả khách, trả lời xin hủy): hỏi lại mỗi 45 giây.
  // Không hỏi dày hơn: 15 giây/lần làm tốn phần lớn lưu lượng Supabase (27/12/2026)
  useLiveRefresh(45000, { pulse: true })

  const cars = carsFor(guests)
  const route = data.routes.find((r) => r.code === routeCode)
  const total = route ? displayTotal(route.price, guests) : 0
  const qrRef = `HT-${requestId.current.slice(0, 6).toUpperCase()}`

  const setCarsTo = useCallback((v: number) => {
    const n = clampCars(v)
    setCarCount(n)
    setCarText(String(n))
  }, [])

  /** Gõ đủ SĐT trùng khách CTV: gắn CTV vào đơn (giữ nguyên gói / số khách quầy đã chọn). Bỏ số thì bỏ gắn. */
  const autoLeadId = useRef<string | null>(null)
  const onAutoMatch = useCallback((m: LeadMatch | null) => {
    if (m) {
      autoLeadId.current = m.id
      setLead(m)
      setSource('CTV')
      setCtvCode(m.ctvCode)
      setName((n) => n || m.customerName)
    } else if (autoLeadId.current) {
      autoLeadId.current = null
      setLead(null)
      setSource('Khách tự đến')
      setCtvCode('')
    }
  }, [])

  function pickLead(m: LeadMatch) {
    setGoneNote(false)
    setLead(m)
    setCarsTo(carsFor(m.guests))
    if (data.routes.some((r) => r.code === m.routeCode)) setRouteCode(m.routeCode)
    setSource('CTV')
    setCtvCode(m.ctvCode)
    setName(m.customerName)
    setPhone('')
  }

  /** Bỏ khách giữ chỗ: trả nguồn khách, CTV, tên về mặc định để không ghi nhầm hoa hồng. */
  function dropLead() {
    setLead(null)
    setSource('Khách tự đến')
    setCtvCode('')
    setName('')
  }

  function validate(): string {
    if (!route) return 'Chọn gói'
    if (source === 'CTV' && !ctvCode) return 'Chọn CTV đã giới thiệu khách'
    if (invOn && (!inv.company.trim() || !isValidTax(inv.tax) || !inv.address.trim())) {
      setMoreOpen(true)
      return 'Hóa đơn điện tử: nhập đủ tên công ty, mã số thuế (10 hoặc 13 số), địa chỉ'
    }
    return ''
  }

  function sell(paymentConfirmed = false) {
    if (busy.current) return
    const problem = validate()
    if (problem) {
      setError(problem)
      toast(problem, 'warning')
      return
    }
    // Chuyển khoản: cho khách quét QR trước, quầy thấy tiền về mới xuất vé
    if (payment !== 'Tiền mặt' && !paymentConfirmed) {
      setError('')
      setQrOpen(true)
      return
    }
    setQrOpen(false)
    setError('')
    busy.current = true
    // Mở sẵn cửa sổ in NGAY lúc bấm (trình duyệt chỉ cho mở khi còn "vừa bấm"; bán nhiều vé xuất nhiều hóa đơn
    // mất vài giây thì mở sau sẽ bị chặn). Lưu xong mới nạp trang vé vào cửa sổ này.
    const printWin = window.open('', '_blank', 'width=420,height=700')
    if (printWin) printWin.document.write('<p style="font:16px sans-serif;padding:16px">Đang lưu vé…</p>')
    start(async () => {
      try {
        const res = await sellAction({
          requestId: requestId.current,
          counter,
          guests,
          routeCode,
          payment,
          source,
          ctvCode: source === 'CTV' ? ctvCode : undefined,
          // Khách CTV giữ chỗ: gửi MÃ giữ chỗ, máy chủ tự lấy SĐT + CTV và đóng giữ chỗ (không gửi số đã che)
          leadId: lead?.id,
          // Hàng chờ đăng ký: gửi MÃ dòng chờ, máy chủ tự lấy SĐT và đóng dòng chờ (không gửi số đã che)
          waitlistId: waitId ?? undefined,
          customerName: name || undefined,
          phone: waitId ? undefined : phone || undefined,
          invoice: invOn
            ? {
                company: inv.company,
                tax: cleanTax(inv.tax),
                address: inv.address,
                phone: inv.phone || undefined,
                email: inv.email.trim() || undefined,
              }
            : undefined,
        })
        if (!res.ok) {
          printWin?.close()
          setError(res.error)
          toast(res.error, 'error')
          return
        }
        const r = res.data
        toast(
          r.codes.length > 1
            ? `Đã bán ${r.codes.length} vé (${r.codes.join(', ')}) — mỗi xe một vé, lái xe quét QR trên vé để nhận chuyến`
            : `Đã bán ${r.code} — lái xe quét QR trên vé để nhận chuyến`,
          'success',
        )
        if (r.invoice?.status === 'da_phat_hanh')
          toast(`Đã xuất hóa đơn số ${r.invoice.invoiceNo}, in trên vé`, 'success')
        else if (r.invoice && (r.invoice.status !== 'bo_qua' || r.invoice.message))
          toast(
            `Hóa đơn chưa xuất được: ${r.invoice.message ?? 'kế toán xuất sau'}. Vé vẫn bán bình thường`,
            'warning',
          )
        // Vé chỉ in SAU khi máy chủ lưu thành công (AGENTS 20)
        const printUrl = `/in/ve/${encodeURIComponent(r.code)}?print=1${r.codes.length > 1 ? `&codes=${encodeURIComponent(r.codes.join(','))}` : ''}`
        const w = printWin ?? window.open(printUrl, '_blank', 'width=420,height=700')
        if (printWin) printWin.location.href = printUrl
        setPrintAsk(r.codes)
        if (!w) toast('Trình duyệt chặn cửa sổ in — cho phép pop-up rồi mở lại vé ở danh sách đơn', 'warning')
        // Về mặc định cho khách tiếp theo
        requestId.current = crypto.randomUUID()
        setCarsTo(1)
        setName('')
        setPhone('')
        setInvOn(false)
        setInv({ company: '', tax: '', address: '', phone: '', email: '' })
        setSource('Khách tự đến')
        setCtvCode('')
        setLead(null)
        // Khách hàng chờ vừa bán xong: bỏ mã dòng chờ, không thì vé kế tiếp bị báo "đã rời hàng chờ"
        setWaitId(null)
        setGoneNote(false)
        setMoreOpen(false)
        router.refresh()
      } catch {
        printWin?.close()
        const msg = 'CHƯA LƯU ĐƯỢC VÉ. Kiểm tra mạng rồi bấm BÁN lại — không in vé khi chưa lưu được.'
        setError(msg)
        toast(msg, 'error')
      } finally {
        busy.current = false
      }
    })
  }

  // Phím tắt trên máy tính quầy: 1–8 chọn gói, +/- số khách, Enter = BÁN (giống legacy)
  const sellRef = useRef(sell)
  sellRef.current = sell
  useEffect(() => {
    function onKey(e: KeyboardEvent) {
      if (qrOpen || printAsk) return
      const el = e.target as HTMLElement
      // đang mở hộp khác hoặc đang thao tác thu bù giờ: Enter không được bán vé
      if (document.querySelector('dialog[open]') || el.closest('[data-no-sell-key]')) return
      const tag = el.tagName.toLowerCase()
      const inGuestBox = el.id === 'qs-guests'
      if (['input', 'select', 'textarea'].includes(tag) && !inGuestBox) return
      if (e.key === 'Enter') {
        e.preventDefault()
        sellRef.current()
        return
      }
      if (inGuestBox) return
      const idx = /^[1-8]$/.test(e.key) ? Number(e.key) - 1 : -1
      const pick = data.routes[idx]
      if (pick) setRouteCode(pick.code)
      else if (e.key === '+' || e.key === '=') setCarsTo(carCount + 1)
      else if (e.key === '-') setCarsTo(carCount - 1)
    }
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [qrOpen, printAsk, carCount, data.routes, setCarsTo])

  const hint =
    data.queueSize >= cars
      ? `Có ${data.queueSize} lái xe sẵn sàng — bán xong lái xe quét QR trên vé để nhận chuyến.`
      : `🔥 Mới có ${data.queueSize}/${cars} lái xe sẵn sàng — vé chờ, nhắc lái xe về bãi nhận khách.`
  const hintBad = data.queueSize < cars
  const qr = vietQrUrl(data.bank, total, qrRef)
  const payOn = 'border-imperial-700 bg-purple-50 text-imperial-800'
  const payOff = 'border-slate-200 text-slate-500'

  return (
    <div className="space-y-3">
      <div className="bg-white rounded-xl p-3 border border-slate-200 flex flex-wrap items-center gap-2 text-xs">
        <label htmlFor="qs-counter" className="font-semibold text-slate-600">
          📍 Quầy:
        </label>
        <select
          id="qs-counter"
          value={counter}
          onChange={(e) => {
            setCounter(e.target.value)
            localStorage.setItem(COUNTER_KEY, e.target.value)
          }}
          className="px-2 py-1.5 rounded-lg border border-slate-300 bg-white font-semibold"
        >
          {COUNTERS.map((c) => (
            <option key={c.value} value={c.value}>
              {c.label}
            </option>
          ))}
        </select>
        <span className="ml-auto font-semibold text-emerald-700">{data.queueSize} lái xe sẵn sàng</span>
        <a
          href="https://anhminhgps.com/map/online"
          target="_blank"
          rel="noopener noreferrer"
          className="px-3 py-1.5 rounded-lg font-bold bg-emerald-600 text-white hover:bg-emerald-700"
        >
          📍 Xem xe ở đâu
        </a>
      </div>

      {canLookupLeads && <LeadLookup onPick={pickLead} />}
      {waitEntry && waitId && (
        <div className="flex items-center gap-2 p-2.5 rounded-xl border border-amber-300 bg-amber-50 text-xs">
          <span className="flex-1 font-semibold text-amber-900">
            Đang bán cho khách hàng chờ số {waitEntry.seq} ({waitEntry.phone}) · {carsFor(waitEntry.guests)}{' '}
            xe
            {waitEntry.ctvName ? ` · CTV ${waitEntry.ctvName}` : ''}
          </span>
          <button
            type="button"
            onClick={() => setWaitId(null)}
            className="px-2 py-1 rounded-lg border border-slate-300 bg-white font-semibold"
          >
            Bỏ
          </button>
        </div>
      )}
      {goneNote && (
        <div
          role="alert"
          className="flex items-center gap-2 p-2.5 rounded-xl border border-rose-300 bg-rose-50 text-xs"
        >
          <span className="flex-1 font-semibold text-rose-800">
            Khách CTV này vừa được bán hoặc đã vào hàng chờ. Xem lại bảng Khách CTV trước khi bán.
          </span>
          <button
            type="button"
            onClick={() => setGoneNote(false)}
            className="px-2 py-1 rounded-lg border border-slate-300 bg-white font-semibold"
          >
            Đóng
          </button>
        </div>
      )}
      {lead && (
        <div className="flex items-center gap-2 p-2.5 rounded-xl border border-emerald-300 bg-emerald-50 text-xs">
          <span className="flex-1 font-semibold text-emerald-900">
            Đang bán cho khách CTV {lead.customerName || ''} ({lead.phoneMasked}) · CTV{' '}
            {lead.ctvName || lead.ctvCode}
          </span>
          <button
            type="button"
            onClick={dropLead}
            className="px-2 py-1 rounded-lg border border-slate-300 bg-white font-semibold"
          >
            Bỏ
          </button>
        </div>
      )}

      <div className="bg-white rounded-xl p-4 border border-slate-200">
        <div className="text-xs font-bold text-slate-500 mb-2">① SỐ XE</div>
        <div className="flex items-center gap-3 flex-wrap">
          <button
            type="button"
            aria-label="Giảm số xe"
            onClick={() => setCarsTo(carCount - 1)}
            className="w-14 h-14 rounded-xl bg-slate-100 hover:bg-slate-200 text-3xl font-bold"
          >
            −
          </button>
          <input
            id="qs-guests"
            type="number"
            min={1}
            max={MAX_CARS}
            value={carText}
            aria-label="Số xe"
            onChange={(e) => {
              setCarText(e.target.value)
              setCarCount(clampCars(Number(e.target.value)))
            }}
            onBlur={() => setCarText(String(carCount))}
            className="w-20 h-14 text-center text-3xl font-extrabold rounded-xl border-2 border-imperial-600"
          />
          <button
            type="button"
            aria-label="Tăng số xe"
            onClick={() => setCarsTo(carCount + 1)}
            className="w-14 h-14 rounded-xl bg-slate-100 hover:bg-slate-200 text-3xl font-bold"
          >
            +
          </button>
          <div className="text-sm">
            → <b className="text-imperial-700 text-lg">{cars} xe</b> · {guests} khách
          </div>
          <div className="flex gap-1.5 ml-auto">
            {[1, 2, 3, 4].map((n) => (
              <button
                key={n}
                type="button"
                onClick={() => setCarsTo(n)}
                className="px-3 py-2 rounded-lg border border-slate-300 text-sm font-semibold"
              >
                {n}
              </button>
            ))}
          </div>
        </div>
        <p className="text-[11px] text-slate-500 mt-2">Mỗi xe tính 7 khách.</p>
      </div>

      <div className="bg-white rounded-xl p-4 border border-slate-200">
        <div className="text-xs font-bold text-slate-500 mb-2">
          ② CHỌN GÓI <span className="font-normal">(phím 1–8)</span>
        </div>
        <div className="grid grid-cols-2 md:grid-cols-4 gap-2">
          {data.routes.map((r, i) => {
            const on = r.code === routeCode
            return (
              <button
                key={r.code}
                type="button"
                aria-pressed={on}
                onClick={() => setRouteCode(r.code)}
                className={`p-2.5 rounded-xl border-2 text-left ${on ? 'border-imperial-700 bg-purple-50 ring-2 ring-imperial-600' : 'border-slate-200 hover:border-imperial-500'}`}
              >
                <div className="text-[10px] text-slate-400 font-bold">{i + 1}</div>
                <div className="text-xs font-bold text-slate-900 leading-tight">{shortRouteName(r.name)}</div>
                <div className="text-sm font-extrabold text-imperial-700 mt-1">
                  {formatVnd(r.price * cars)}
                </div>
                {cars > 1 && (
                  <div className="text-[10px] text-slate-500">
                    {cars} × {formatVnd(r.price)}
                  </div>
                )}
              </button>
            )
          })}
        </div>
        {canCollect && (
          <OvertimeCollectPanel
            due={data.overtimeDue}
            done={data.overtimeDone}
            rates={data.overtimeRates}
            requests={data.waiveRequests}
            canAsk={canAskWaive}
            bank={data.bank}
          />
        )}
      </div>

      <div className="bg-white rounded-xl p-4 border border-slate-200">
        <div className="text-xs font-bold text-slate-500 mb-2">③ THANH TOÁN</div>
        <div className="grid grid-cols-2 gap-2">
          <button
            type="button"
            aria-pressed={payment === 'Tiền mặt'}
            onClick={() => setPayment('Tiền mặt')}
            className={`py-3 rounded-xl border-2 text-base font-bold ${payment === 'Tiền mặt' ? payOn : payOff}`}
          >
            💵 Tiền mặt
          </button>
          <button
            type="button"
            aria-pressed={payment !== 'Tiền mặt'}
            onClick={() => setPayment('Chuyển khoản QR')}
            className={`py-3 rounded-xl border-2 text-base font-bold ${payment !== 'Tiền mặt' ? payOn : payOff}`}
          >
            🏦 Chuyển khoản
          </button>
        </div>
        <label htmlFor="qs-phone" className="block mt-4 mb-2 text-xs font-bold text-slate-500">
          📞 SỐ ĐIỆN THOẠI KHÁCH <span className="font-normal">(không bắt buộc)</span>
        </label>
        <input
          id="qs-phone"
          value={waitId && waitEntry?.phone ? waitEntry.phone : phone}
          onChange={(e) => setPhone(e.target.value)}
          readOnly={!!waitId && !!waitEntry?.phone}
          type="tel"
          inputMode="numeric"
          autoComplete="off"
          placeholder={lead ? 'Đã có số của khách CTV' : '0905 …'}
          className="w-full px-3 py-3 rounded-xl border-2 border-slate-200 text-base font-semibold focus:border-imperial-700 outline-none"
        />
        <LeadAutoMatch phone={phone} onMatch={onAutoMatch} />
        {dups.length > 0 && (
          <div
            role="alert"
            className="mt-2 p-2.5 rounded-lg bg-amber-50 border border-amber-300 text-xs text-amber-900"
          >
            <b>⚠ Số này đã có đơn hôm nay</b> — kiểm tra có phải trùng đoàn không trước khi bán:
            {dups.map((d) => (
              <div key={d.code} className="mt-0.5">
                {d.code.slice(-7)} · {d.status} · {d.guests} khách · {d.vehicles} xe
                {d.routeName ? ` · ${d.routeName.replace(/\s*\(.*\)\s*$/, '')}` : ''}
              </div>
            ))}
          </div>
        )}
        <details open={moreOpen} onToggle={(e) => setMoreOpen(e.currentTarget.open)} className="mt-3 text-xs">
          <summary className="cursor-pointer text-imperial-700 font-semibold">
            + Thêm: tên trưởng đoàn, nguồn CTV, hóa đơn
          </summary>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2 mt-2">
            <input
              aria-label="Tên khách"
              value={name}
              onChange={(e) => setName(e.target.value)}
              placeholder="Tên khách / trưởng đoàn"
              className={field}
            />
            <select
              aria-label="Nguồn khách"
              value={source}
              onChange={(e) => setSource(e.target.value)}
              className={`${field} bg-white`}
            >
              {groupedSources().map(([group, items]) => (
                <optgroup key={group} label={group}>
                  {items.map((s) => (
                    <option key={s.value} value={s.value}>
                      {s.label}
                    </option>
                  ))}
                </optgroup>
              ))}
            </select>
            {source === 'CTV' && (
              <select
                aria-label="CTV"
                value={ctvCode}
                onChange={(e) => setCtvCode(e.target.value)}
                className={`${field} bg-white`}
              >
                <option value="">-- Chọn CTV --</option>
                {data.ctvs.map((c) => (
                  <option key={c.code} value={c.code}>
                    {c.code} · {c.name}
                  </option>
                ))}
              </select>
            )}
          </div>
          <label className="flex items-center gap-2 mt-2 font-semibold text-slate-700">
            <input
              type="checkbox"
              checked={invOn}
              onChange={(e) => setInvOn(e.target.checked)}
              className="w-4 h-4"
            />{' '}
            🧾 Khách lấy hóa đơn điện tử (đoàn / HDV)
          </label>
          {invOn && (
            <p className={`text-xs font-semibold ${invoiceLinked ? 'text-rose-700' : 'text-amber-700'}`}>
              {invoiceLinked
                ? 'Bấm BÁN là phát hành hóa đơn thật ngay (không xóa được), số hóa đơn in trên vé. Chỉ tiền vé, bù giờ có hóa đơn riêng.'
                : 'Chưa nối Viettel: bấm BÁN chỉ bán vé, hóa đơn điện tử chưa phát hành, kế toán làm bù sau. Chỉ tiền vé, bù giờ có hóa đơn riêng.'}
            </p>
          )}
          {invOn && (
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2 mt-2 p-2 rounded-lg bg-amber-50 border border-amber-200">
              <input
                aria-label="Tên công ty"
                value={inv.company}
                onChange={(e) => setInv({ ...inv, company: e.target.value })}
                placeholder="Tên công ty *"
                className={`${field} sm:col-span-2`}
              />
              <input
                aria-label="Mã số thuế"
                value={inv.tax}
                onChange={(e) => setInv({ ...inv, tax: e.target.value })}
                placeholder="Mã số thuế *"
                inputMode="numeric"
                className={field}
              />
              <input
                aria-label="SĐT liên hệ"
                value={inv.phone}
                onChange={(e) => setInv({ ...inv, phone: e.target.value })}
                type="tel"
                placeholder="SĐT liên hệ"
                className={field}
              />
              <input
                aria-label="Email nhận hóa đơn"
                value={inv.email}
                onChange={(e) => setInv({ ...inv, email: e.target.value })}
                type="email"
                inputMode="email"
                placeholder="Email nhận hóa đơn"
                className={`${field} sm:col-span-2`}
              />
              <input
                aria-label="Địa chỉ công ty"
                value={inv.address}
                onChange={(e) => setInv({ ...inv, address: e.target.value })}
                placeholder="Địa chỉ công ty *"
                className={`${field} sm:col-span-2`}
              />
            </div>
          )}
        </details>
      </div>

      <button
        type="button"
        disabled={pending || !route}
        onClick={() => sell()}
        className="w-full py-5 rounded-2xl text-xl font-extrabold text-slate-900 gold-gradient shadow-md hover:opacity-95 disabled:opacity-60"
      >
        {pending ? 'ĐANG LƯU…' : `BÁN · ${formatVnd(total)}  (Enter)`}
      </button>
      <p className={`text-center text-xs ${hintBad ? 'text-rose-600 font-semibold' : 'text-slate-600'}`}>
        {hint}
      </p>
      <p role="alert" className="text-center text-xs font-semibold text-rose-700 min-h-[1rem]">
        {error}
      </p>

      <Modal
        open={printAsk !== null}
        onClose={() => setPrintAsk(null)}
        title="🖨️ Đã in vé chưa?"
        subtitle="Nhìn thấy giấy ra đủ rồi mới bấm Đã in rồi"
        size="max-w-sm"
      >
        {printAsk && (
          <div className="space-y-3 text-center">
            <div className="text-sm text-slate-700">
              {printAsk.length > 1 ? `${printAsk.length} vé: ` : 'Vé '}
              <b>{printAsk.join(', ')}</b>
            </div>
            <div className="grid grid-cols-2 gap-2">
              <button
                type="button"
                onClick={() => {
                  const first = printAsk[0]
                  if (!first) return
                  const more = printAsk.length > 1 ? `&codes=${encodeURIComponent(printAsk.join(','))}` : ''
                  window.open(
                    `/in/ve/${encodeURIComponent(first)}?print=1${more}`,
                    '_blank',
                    'width=420,height=700',
                  )
                }}
                className="py-3 rounded-xl border-2 border-slate-300 bg-white font-extrabold"
              >
                In lại
              </button>
              <button
                type="button"
                onClick={async () => {
                  const codes = printAsk
                  setPrintAsk(null)
                  const res = await safeAction(markPrintedAction(codes))
                  toast(res.ok ? 'Đã ghi nhận đã in vé' : res.error, res.ok ? 'success' : 'error')
                  router.refresh()
                }}
                className="py-3 rounded-xl bg-emerald-600 text-white font-extrabold"
              >
                Đã in rồi
              </button>
            </div>
            <button
              type="button"
              onClick={() => setPrintAsk(null)}
              className="text-xs text-slate-500 underline"
            >
              Để sau (vé sẽ nằm trong danh sách "Chưa in")
            </button>
          </div>
        )}
      </Modal>

      <Modal
        open={qrOpen}
        onClose={() => setQrOpen(false)}
        title="🏦 Khách quét mã chuyển khoản"
        subtitle="Chỉ xuất vé khi đã thấy tiền về"
        size="max-w-sm"
      >
        {qrOpen && (
          <div className="text-center">
            <div className="text-3xl font-extrabold text-imperial-700 my-2">{formatVnd(total)}</div>
            {qr ? (
              <>
                {/* biome-ignore lint/performance/noImgElement: ảnh QR VietQR từ dịch vụ ngoài */}
                <img src={qr} alt="QR chuyển khoản" className="mx-auto w-56 h-auto" />
                <div className="text-xs text-slate-600 font-semibold">
                  {data.bank?.bankCode} · {data.bank?.bankAcc} · {data.bank?.bankName}
                </div>
                <div className="text-xs text-slate-500">
                  Nội dung: <b>{qrRef}</b>
                </div>
              </>
            ) : (
              <div className="p-3 rounded-lg bg-amber-50 text-amber-800 text-xs">
                Chưa cài tài khoản nhận chuyển khoản (Cài đặt) — đưa khách số tài khoản công ty.
              </div>
            )}
            <p className="text-xs text-rose-700 font-semibold mt-3">
              Chỉ bấm khi đã thấy tiền về hoặc khách đưa màn hình báo chuyển THÀNH CÔNG.
            </p>
            <button
              type="button"
              onClick={() => sell(true)}
              className="w-full mt-2 py-4 rounded-xl bg-emerald-600 text-white text-lg font-extrabold"
            >
              ✅ ĐÃ NHẬN TIỀN · XUẤT VÉ
            </button>
            <button
              type="button"
              onClick={() => setQrOpen(false)}
              className="w-full mt-2 py-2.5 rounded-xl border border-slate-300 font-semibold"
            >
              Hủy · khách chưa chuyển
            </button>
          </div>
        )}
      </Modal>
    </div>
  )
}
