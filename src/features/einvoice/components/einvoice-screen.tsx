'use client'

import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDate, formatDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import { issueEinvoiceAction, recheckEinvoiceAction, saveEinvoiceSettingsAction } from '../actions'
import { NEEDS_RECHECK, STATUS_LABEL } from '../domain/status'
import type { EinvoiceData } from '../schemas'

const field = 'px-3 py-2 rounded-lg border border-slate-300 w-full'
type Draft = {
  groupKey: string
  company: string
  taxCode: string
  address: string
  email: string
  total: number
}

const chip = (s: string) =>
  s === 'da_phat_hanh'
    ? 'bg-emerald-100 text-emerald-800'
    : s === 'loi_du_lieu'
      ? 'bg-rose-100 text-rose-800'
      : 'bg-amber-100 text-amber-800'

export function EinvoiceScreen({
  data,
  configured,
  canIssue,
}: {
  data: EinvoiceData
  configured: boolean
  canIssue: boolean
}) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const [draft, setDraft] = useState<Draft | null>(null)
  const s = data.settings
  const settingsOk = [
    'einvoice_vat_percent',
    'einvoice_template_code',
    'einvoice_series',
    'einvoice_seller_name',
    'einvoice_seller_address',
  ].every((k) => (s[k] ?? '') !== '')
  const [openSettings, setOpenSettings] = useState(!settingsOk)
  const [vat, setVat] = useState(s.einvoice_vat_percent ?? '')
  const [template, setTemplate] = useState(s.einvoice_template_code ?? '')
  const [series, setSeries] = useState(s.einvoice_series ?? '')
  const [sellerName, setSellerName] = useState(s.einvoice_seller_name ?? '')
  const [sellerAddress, setSellerAddress] = useState(s.einvoice_seller_address ?? '')

  const saveSettings = () =>
    start(async () => {
      const res = await safeAction(
        saveEinvoiceSettingsAction({ vat: Number(vat), template, series, sellerName, sellerAddress }),
      )
      if (!res.ok) return toast(res.error, 'error')
      toast('Đã lưu cấu hình hóa đơn', 'success')
      setOpenSettings(false)
      router.refresh()
    })

  const issue = () => {
    if (!draft) return
    start(async () => {
      const res = await safeAction(
        issueEinvoiceAction({
          groupKey: draft.groupKey,
          company: draft.company,
          taxCode: draft.taxCode,
          address: draft.address,
          email: draft.email || undefined,
        }),
      )
      if (!res.ok) return toast(res.error, 'error')
      setDraft(null)
      toast(
        res.data.status === 'da_phat_hanh'
          ? `Đã xuất hóa đơn số ${res.data.invoiceNo}`
          : 'Chưa có số hóa đơn. Đợi 90 giây rồi bấm “Kiểm tra lại”, đừng xuất lại',
        res.data.status === 'da_phat_hanh' ? 'success' : 'error',
      )
      router.refresh()
    })
  }

  const recheck = (id: number) =>
    start(async () => {
      const res = await safeAction(recheckEinvoiceAction(id))
      if (!res.ok) return toast(res.error, 'error')
      toast(
        res.data.status === 'da_phat_hanh'
          ? `Có số hóa đơn ${res.data.invoiceNo}`
          : 'Viettel chưa cấp số, thử lại sau',
        res.data.status === 'da_phat_hanh' ? 'success' : 'error',
      )
      router.refresh()
    })

  return (
    <div className="space-y-4 max-w-5xl">
      {s.einvoice_locked !== '0' && (
        <p
          role="alert"
          className="rounded-xl bg-rose-50 border-2 border-rose-400 p-3 text-sm font-bold text-rose-800"
        >
          🔒 Hóa đơn điện tử đang bị KHÓA (đang test). Bán vé và in vé bình thường, nhưng không có hóa đơn nào
          được gửi lên Viettel, kể cả bấm Xuất. Chỉ chủ mới mở khóa được.
        </p>
      )}
      {!configured && (
        <p
          role="alert"
          className="rounded-xl bg-amber-50 border border-amber-300 p-3 text-sm font-semibold text-amber-900"
        >
          Chưa nối Viettel: máy chủ chưa có tài khoản SInvoice. Xem danh sách được, nhưng chưa bấm Xuất được.
        </p>
      )}

      <section className="rounded-xl bg-white border border-slate-200 p-4 space-y-3">
        <div className="flex items-center justify-between gap-2">
          <h3 className="font-extrabold text-slate-900">Cài đặt hóa đơn {settingsOk ? '✅' : '⚠️ chưa đủ'}</h3>
          {canIssue && (
            <button
              type="button"
              onClick={() => setOpenSettings((v) => !v)}
              className="text-sm font-bold text-imperial-700"
            >
              {openSettings ? 'Thu gọn' : 'Sửa'}
            </button>
          )}
        </div>
        {openSettings && canIssue ? (
          <div className="grid sm:grid-cols-2 gap-3 text-sm">
            <label className="space-y-1 font-semibold">
              Thuế suất GTGT (%)
              <input
                value={vat}
                onChange={(e) => setVat(e.target.value)}
                inputMode="decimal"
                placeholder="VD 8"
                className={field}
              />
            </label>
            <label className="space-y-1 font-semibold">
              Mẫu số
              <input
                value={template}
                onChange={(e) => setTemplate(e.target.value)}
                placeholder="VD 1/001"
                className={field}
              />
            </label>
            <label className="space-y-1 font-semibold">
              Ký hiệu
              <input
                value={series}
                onChange={(e) => setSeries(e.target.value)}
                placeholder="VD C26TAA"
                className={field}
              />
            </label>
            <label className="space-y-1 font-semibold">
              Tên bên bán
              <input value={sellerName} onChange={(e) => setSellerName(e.target.value)} className={field} />
            </label>
            <label className="space-y-1 font-semibold sm:col-span-2">
              Địa chỉ bên bán
              <input
                value={sellerAddress}
                onChange={(e) => setSellerAddress(e.target.value)}
                className={field}
              />
            </label>
            <p className="sm:col-span-2 text-xs text-slate-500">
              Mẫu số, ký hiệu lấy trên web SInvoice (phải khớp thông báo phát hành). Giá vé được coi là ĐÃ GỒM
              thuế.
            </p>
            <button
              type="button"
              disabled={pending}
              onClick={saveSettings}
              className="sm:col-span-2 py-2 rounded-xl bg-imperial-600 text-white font-bold disabled:opacity-50"
            >
              Lưu cài đặt
            </button>
          </div>
        ) : (
          <p className="text-sm text-slate-600">
            Thuế {s.einvoice_vat_percent ?? '—'}% · Mẫu {s.einvoice_template_code ?? '—'} · Ký hiệu{' '}
            {s.einvoice_series ?? '—'} · {s.einvoice_seller_name ?? '—'}
            {s.einvoice_vat_next && s.einvoice_vat_next_from && (
              <span className="block font-semibold text-amber-700">
                Từ {s.einvoice_vat_next_from.split('-').reverse().join('/')} tự đổi sang thuế{' '}
                {s.einvoice_vat_next}%{s.einvoice_series_next ? `, ký hiệu ${s.einvoice_series_next}` : ''}
              </span>
            )}
          </p>
        )}
      </section>

      <section className="rounded-xl bg-white border border-slate-200 p-4 space-y-2">
        <h3 className="font-extrabold text-slate-900">Chờ xuất hóa đơn ({data.eligible.length})</h3>
        <p className="text-xs text-slate-500">
          Vé đã Hoàn tất, đã thu tiền, có thông tin công ty, 31 ngày gần nhất. Mỗi vé một hóa đơn.
        </p>
        {data.eligible.length === 0 && <p className="text-sm text-slate-500">Không có vé nào đang chờ.</p>}
        {data.eligible.map((g) => (
          <div
            key={g.group_key}
            className="flex flex-wrap items-center gap-3 rounded-lg border border-slate-200 p-3"
          >
            <div className="flex-1 min-w-48">
              <div className="font-bold text-slate-900">{g.company}</div>
              <div className="text-xs text-slate-600">
                MST {g.tax_code} · {formatDate(g.day)} · {g.order_codes.length} xe · {g.guests} khách
              </div>
              <div className="text-xs text-slate-500">{g.order_codes.join(', ')}</div>
            </div>
            <div className="font-extrabold">{formatVnd(g.total)}</div>
            {canIssue && (
              <button
                type="button"
                disabled={!configured || !settingsOk}
                onClick={() =>
                  setDraft({
                    groupKey: g.group_key,
                    company: g.company ?? '',
                    taxCode: g.tax_code ?? '',
                    address: g.address ?? '',
                    email: '',
                    total: g.total,
                  })
                }
                className="px-4 py-2 rounded-lg bg-imperial-600 text-white font-bold disabled:opacity-40"
              >
                🧾 Xuất HĐĐT
              </button>
            )}
          </div>
        ))}
      </section>

      <section className="rounded-xl bg-white border border-slate-200 p-4 space-y-2">
        <h3 className="font-extrabold text-slate-900">Hóa đơn đã xuất ({data.invoices.length})</h3>
        {data.invoices.length === 0 && <p className="text-sm text-slate-500">Chưa có hóa đơn nào.</p>}
        {data.invoices.map((i) => (
          <div
            key={i.id}
            className="flex flex-wrap items-center gap-3 rounded-lg border border-slate-200 p-3"
          >
            <div className="flex-1 min-w-48">
              <div className="font-bold text-slate-900">
                {i.buyer_company}
                {i.kind === 'bu_gio' && (
                  <span className="ml-2 px-2 py-0.5 rounded bg-amber-100 text-amber-900 text-xs">Bù giờ</span>
                )}
              </div>
              <div className="text-xs text-slate-600">
                MST {i.buyer_tax_code} · {i.order_codes.join(', ')} · {formatDateTime(i.created_at)}
              </div>
              {i.error_code && i.status !== 'da_phat_hanh' && (
                <div className="text-xs text-rose-700">Mã lỗi: {i.error_code}</div>
              )}
            </div>
            <span className={`px-2 py-1 rounded text-xs font-bold ${chip(i.status)}`}>
              {STATUS_LABEL[i.status]}
              {i.invoice_no ? ` · số ${i.invoice_no}` : ''}
            </span>
            <div className="font-extrabold">{formatVnd(i.total_with_tax)}</div>
            {i.status === 'da_phat_hanh' && (
              <a
                href={`/api/hddt/${i.id}/pdf`}
                className="px-3 py-2 rounded-lg border border-slate-300 font-bold text-sm"
              >
                Tải PDF
              </a>
            )}
            {canIssue && NEEDS_RECHECK.includes(i.status) && (
              <button
                type="button"
                disabled={pending}
                onClick={() => recheck(i.id)}
                className="px-3 py-2 rounded-lg bg-amber-500 text-white font-bold text-sm disabled:opacity-50"
              >
                Kiểm tra lại
              </button>
            )}
            {canIssue && i.status === 'loi_du_lieu' && (
              <button
                type="button"
                disabled={!configured}
                onClick={() =>
                  setDraft({
                    groupKey: i.group_key,
                    company: i.buyer_company,
                    taxCode: i.buyer_tax_code ?? '',
                    address: i.buyer_address,
                    email: i.buyer_email ?? '',
                    total: i.total_with_tax,
                  })
                }
                className="px-3 py-2 rounded-lg bg-imperial-600 text-white font-bold text-sm disabled:opacity-40"
              >
                Sửa và gửi lại
              </button>
            )}
          </div>
        ))}
      </section>

      <Modal open={draft !== null} onClose={() => setDraft(null)} title="Xuất hóa đơn điện tử">
        {draft && (
          <div className="space-y-3 text-sm">
            <label className="block space-y-1 font-semibold">
              Tên công ty
              <input
                value={draft.company}
                onChange={(e) => setDraft({ ...draft, company: e.target.value })}
                className={field}
              />
            </label>
            <label className="block space-y-1 font-semibold">
              Mã số thuế
              <input
                value={draft.taxCode}
                onChange={(e) => setDraft({ ...draft, taxCode: e.target.value })}
                inputMode="numeric"
                className={field}
              />
            </label>
            <label className="block space-y-1 font-semibold">
              Địa chỉ
              <input
                value={draft.address}
                onChange={(e) => setDraft({ ...draft, address: e.target.value })}
                className={field}
              />
            </label>
            <label className="block space-y-1 font-semibold">
              Email nhận hóa đơn (không bắt buộc)
              <input
                value={draft.email}
                onChange={(e) => setDraft({ ...draft, email: e.target.value })}
                inputMode="email"
                className={field}
              />
            </label>
            <p className="rounded-lg bg-slate-50 p-2 text-xs text-slate-600">
              Tổng cộng {formatVnd(draft.total)} (đã gồm thuế {s.einvoice_vat_percent ?? '?'}%). Máy chủ sẽ
              tách trước thuế / thuế và kiểm khớp với tiền đã thu. Bấm Xuất là phát hành thật, không xóa được.
            </p>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setDraft(null)}
                className="flex-1 py-2 rounded-xl border border-slate-300 font-semibold"
              >
                Thôi
              </button>
              <button
                type="button"
                disabled={pending}
                onClick={issue}
                className="flex-1 py-2 rounded-xl bg-imperial-600 text-white font-extrabold disabled:opacity-50"
              >
                {pending ? 'Đang gửi Viettel…' : 'XUẤT HÓA ĐƠN'}
              </button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
