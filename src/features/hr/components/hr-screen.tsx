'use client'

import { useRouter } from 'next/navigation'
import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import {
  resetAccountAction,
  resetActivationAction,
  saveAttendanceSettingsAction,
  savePricingAction,
  saveStaffAction,
  setStaffActiveAction,
  viewActivationCodeAction,
} from '../actions'
import {
  type AttReport,
  attendanceCsv,
  attStatus,
  type PriceRow,
  ROLES,
  roleLabel,
  type StaffRow,
  statusText,
  TEAMS,
} from '../domain/hr'

type Props = {
  staff: StaffRow[] | null
  pricing: PriceRow[] | null
  attendance: AttReport | null
  canEdit: boolean
  canCode: boolean
  canPrice: boolean
  canSettings: boolean
}

const field = 'w-full px-3 py-2 rounded-lg border border-slate-300 text-sm bg-white'
const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const gold = 'px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient disabled:opacity-60'
const hm = (iso: string | null) => (iso ? formatDateTime(iso).slice(0, 5) : '')

type StaffForm = {
  code: string
  isNew: boolean
  name: string
  phone: string
  dept: string
  title: string
  role: string
  team: string
  gender: '' | 'nam' | 'nu'
  leader: boolean
  rate: string
}
const blankStaff: StaffForm = {
  code: '',
  isNew: true,
  name: '',
  phone: '',
  dept: '',
  title: '',
  role: 'lai_xe',
  team: '',
  gender: '',
  leader: false,
  rate: '5000',
}
type PriceForm = {
  code: string
  isNew: boolean
  name: string
  group: string
  minutes: string
  price: string
  maxGuests: string
  active: boolean
  reason: string
}
const blankPrice: PriceForm = {
  code: '',
  isNew: true,
  name: '',
  group: 'Nhóm 1',
  minutes: '',
  price: '',
  maxGuests: '7',
  active: true,
  reason: '',
}
const num = (s: string) => Number(s.replace(/\./g, '').replace(',', '.'))

/** Nhân sự & Bảng giá (M11): tab Nhân sự, Chấm công, Bảng giá. Ẩn nút theo quyền chỉ là tiện; máy chủ kiểm lại. */
export function HrScreen({ staff, pricing, attendance, canEdit, canCode, canPrice, canSettings }: Props) {
  const router = useRouter()
  const toast = useToast()
  const [pending, start] = useTransition()
  const tabs = [
    ...(staff ? [{ key: 'staff', label: 'Nhân sự' }] : []),
    ...(attendance ? [{ key: 'att', label: 'Chấm công' }] : []),
    ...(pricing ? [{ key: 'price', label: 'Bảng giá' }] : []),
  ]
  const [tab, setTab] = useState(tabs[0]?.key ?? 'staff')
  const [q, setQ] = useState('')
  const [sf, setSf] = useState<StaffForm | null>(null)
  const [lock, setLock] = useState<{ s: StaffRow; active: boolean } | null>(null)
  const [reason, setReason] = useState('')
  const [pwd, setPwd] = useState<StaffRow | null>(null)
  const [codeView, setCodeView] = useState<{ s: StaffRow; code: string | null } | null>(null)
  const [pf, setPf] = useState<PriceForm | null>(null)
  const [cfg, setCfg] = useState<{ start: string; grace: string; radius: string } | null>(null)

  const list = (staff ?? []).filter(
    (s) => !q || `${s.code} ${s.name} ${s.phone} ${s.dept}`.toLowerCase().includes(q.toLowerCase()),
  )

  const run = <T,>(
    p: Promise<{ ok: true; data: T } | { ok: false; error: string }>,
    msg: (d: T) => string,
    after?: (d: T) => void,
  ) =>
    start(async () => {
      const res = await safeAction(p)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(msg(res.data), 'success')
      after?.(res.data)
    })

  function saveStaff() {
    if (!sf) return
    const f = sf
    run(
      saveStaffAction({
        code: f.code,
        isNew: f.isNew,
        name: f.name,
        phone: f.phone,
        dept: f.dept,
        title: f.title,
        role: f.role,
        team: f.role === 'lai_xe' ? f.team : '',
        gender: f.gender,
        leader: f.role === 'lai_xe' && f.leader,
        rate: num(f.rate) || 0,
      }),
      (d) =>
        f.isNew
          ? `Đã thêm nhân sự ${d.code}. Vào "Mã kích hoạt" để lấy mã cho người đó`
          : `Đã cập nhật ${d.code}`,
      () => setSf(null),
    )
  }

  function savePrice() {
    if (!pf) return
    const f = pf
    run(
      savePricingAction({
        code: f.code,
        isNew: f.isNew,
        name: f.name,
        group: f.group,
        minutes: f.minutes.trim() === '' ? null : num(f.minutes),
        price: num(f.price),
        maxGuests: num(f.maxGuests),
        active: f.active,
        reason: f.reason,
      }),
      () => `Đã lưu gói ${f.code}`,
      () => setPf(null),
    )
  }

  function exportAtt() {
    if (!attendance) return
    const url = URL.createObjectURL(
      new Blob([attendanceCsv(attendance, hm)], { type: 'text/csv;charset=utf-8' }),
    )
    const a = document.createElement('a')
    a.href = url
    a.download = `cham_cong_${attendance.day}.csv`
    a.click()
    setTimeout(() => URL.revokeObjectURL(url), 1000)
  }

  return (
    <div className="space-y-6">
      <div className="flex gap-2 flex-wrap">
        {tabs.map((t) => (
          <button
            key={t.key}
            type="button"
            onClick={() => setTab(t.key)}
            className={`px-4 py-2 rounded-lg text-sm font-bold ${tab === t.key ? 'text-imperial-900 gold-gradient' : 'bg-white border border-slate-300'}`}
          >
            {t.label}
          </button>
        ))}
      </div>

      {tab === 'staff' && staff && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
          <div className="p-4 flex flex-wrap items-center justify-between gap-2 border-b border-slate-100">
            <h4 className="text-sm font-bold">
              Danh sách nhân sự ({staff.filter((s) => s.active).length} đang hoạt động / {staff.length})
            </h4>
            <div className="flex items-center gap-2">
              <input
                aria-label="Tìm nhân sự"
                placeholder="Tìm tên, mã, SĐT…"
                value={q}
                onChange={(e) => setQ(e.target.value)}
                className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
              />
              {canEdit && (
                <button type="button" className={gold} onClick={() => setSf({ ...blankStaff })}>
                  + Thêm nhân sự
                </button>
              )}
            </div>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead className="bg-slate-50 text-slate-500">
                <tr>
                  <th className="text-left p-2">Mã</th>
                  <th className="text-left p-2">Họ tên</th>
                  <th className="text-left p-2">SĐT</th>
                  <th className="text-left p-2">Phòng ban / chức danh</th>
                  <th className="text-left p-2">Vai trò</th>
                  <th className="text-left p-2">Tài khoản</th>
                  <th className="p-2" />
                </tr>
              </thead>
              <tbody>
                {list.map((s) => (
                  <tr key={s.code} className={`border-t border-slate-100 ${s.active ? '' : 'opacity-50'}`}>
                    <td className="p-2 font-mono">{s.code}</td>
                    <td className="p-2 font-semibold">
                      {s.name}
                      {s.leader && <span className="ml-1 text-[10px] text-amber-700">★ Tổ trưởng</span>}
                      {s.team && <span className="block font-normal text-slate-500">{s.team}</span>}
                    </td>
                    <td className="p-2">{s.phone}</td>
                    <td className="p-2">
                      {s.dept}
                      {s.title && <span className="block text-slate-500">{s.title}</span>}
                    </td>
                    <td className="p-2">{roleLabel(s.role)}</td>
                    <td className="p-2">
                      {!s.active ? 'Đã khoá' : s.activated ? 'Đã kích hoạt' : 'Chưa kích hoạt'}
                    </td>
                    <td className="p-2 text-right whitespace-nowrap space-x-1">
                      {canEdit && (
                        <button
                          type="button"
                          className={btn}
                          onClick={() =>
                            setSf({
                              code: s.code,
                              isNew: false,
                              name: s.name,
                              phone: s.phone,
                              dept: s.dept,
                              title: s.title,
                              role: s.role,
                              team: s.team,
                              gender: s.gender ?? '',
                              leader: s.leader,
                              rate: String(s.rate),
                            })
                          }
                        >
                          Sửa
                        </button>
                      )}
                      {canCode && s.active && !s.activated && (
                        <button type="button" className={btn} onClick={() => setCodeView({ s, code: null })}>
                          Mã kích hoạt
                        </button>
                      )}
                      {canCode && s.active && s.activated && (
                        <button
                          type="button"
                          className={btn}
                          onClick={() => {
                            setPwd(s)
                            setReason('')
                          }}
                        >
                          Cấp lại mật khẩu
                        </button>
                      )}
                      {canEdit && (
                        <button
                          type="button"
                          className={`${btn} ${s.active ? 'text-rose-700' : 'text-emerald-700'}`}
                          onClick={() => {
                            setLock({ s, active: !s.active })
                            setReason('')
                          }}
                        >
                          {s.active ? 'Khoá' : 'Mở khoá'}
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      )}

      {tab === 'att' && attendance && (
        <section className="space-y-4">
          <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center justify-between gap-2">
            <div>
              <h4 className="text-sm font-bold">Chấm công theo định vị</h4>
              <p className="text-xs text-slate-500">
                Vào ca {attendance.start} · cho phép trễ {attendance.grace} phút · bán kính{' '}
                {attendance.radius} m. Kỷ luật chỉ hiển thị số lần, không tự xử lý.
              </p>
            </div>
            <div className="flex items-center gap-2 flex-wrap">
              <input
                type="date"
                aria-label="Chọn ngày"
                value={attendance.day}
                onChange={(e) => e.target.value && router.push(`/nhan-su?day=${e.target.value}`)}
                className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
              />
              <button type="button" className={btn} onClick={exportAtt}>
                Xuất CSV
              </button>
              {canSettings && (
                <button
                  type="button"
                  className={btn}
                  onClick={() =>
                    setCfg({
                      start: attendance.start,
                      grace: String(attendance.grace),
                      radius: String(attendance.radius),
                    })
                  }
                >
                  Cấu hình
                </button>
              )}
            </div>
          </div>
          <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-x-auto">
            <table className="w-full text-xs">
              <thead className="bg-slate-50 text-slate-500">
                <tr>
                  <th className="text-left p-2">Nhân sự</th>
                  <th className="text-left p-2">Vào</th>
                  <th className="text-left p-2">Ra</th>
                  <th className="text-left p-2">Nơi</th>
                  <th className="text-right p-2">Cách</th>
                  <th className="text-left p-2">Trạng thái</th>
                </tr>
              </thead>
              <tbody>
                {attendance.rows.length === 0 && (
                  <tr>
                    <td colSpan={6} className="p-4 text-center text-slate-500">
                      Chưa có dữ liệu
                    </td>
                  </tr>
                )}
                {attendance.rows.map((r) => (
                  <tr key={r.code} className="border-t border-slate-100">
                    <td className="p-2 font-semibold">
                      {r.name}
                      <span className="block font-mono font-normal text-slate-500">{r.code}</span>
                    </td>
                    <td className="p-2">{hm(r.vao)}</td>
                    <td className="p-2">{hm(r.ra)}</td>
                    <td className="p-2">{r.place}</td>
                    <td className="p-2 text-right">{r.distanceM === null ? '' : `${r.distanceM} m`}</td>
                    <td
                      className={`p-2 font-semibold ${attStatus(r) === 'tre' ? 'text-amber-700' : attStatus(r) === 'chua' ? 'text-rose-700' : 'text-emerald-700'}`}
                    >
                      {statusText(r)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-x-auto">
            <h4 className="p-4 text-sm font-bold border-b border-slate-100">
              Tổng hợp tháng {attendance.day.slice(5, 7)}/{attendance.day.slice(0, 4)}
            </h4>
            <table className="w-full text-xs">
              <thead className="bg-slate-50 text-slate-500">
                <tr>
                  <th className="text-left p-2">Nhân sự</th>
                  <th className="text-right p-2">Ngày công</th>
                  <th className="text-right p-2">Lần trễ</th>
                  <th className="text-right p-2">Phút trễ</th>
                </tr>
              </thead>
              <tbody>
                {attendance.month.length === 0 && (
                  <tr>
                    <td colSpan={4} className="p-4 text-center text-slate-500">
                      Chưa có dữ liệu
                    </td>
                  </tr>
                )}
                {attendance.month.map((m) => (
                  <tr key={m.code} className="border-t border-slate-100">
                    <td className="p-2">
                      {m.name} <span className="font-mono text-slate-500">{m.code}</span>
                    </td>
                    <td className="p-2 text-right">{m.days}</td>
                    <td className="p-2 text-right">{m.lateDays}</td>
                    <td className="p-2 text-right">{m.lateMin}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      )}

      {tab === 'price' && pricing && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
          <div className="p-4 flex items-center justify-between border-b border-slate-100">
            <h4 className="text-sm font-bold">Bảng giá gói ({pricing.length})</h4>
            {canPrice && (
              <button type="button" className={gold} onClick={() => setPf({ ...blankPrice })}>
                + Thêm gói
              </button>
            )}
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead className="bg-slate-50 text-slate-500">
                <tr>
                  <th className="text-left p-2">Mã</th>
                  <th className="text-left p-2">Tên gói</th>
                  <th className="text-left p-2">Nhóm</th>
                  <th className="text-right p-2">Số phút</th>
                  <th className="text-right p-2">Giá / xe</th>
                  <th className="text-right p-2">Khách tối đa</th>
                  <th className="text-left p-2">Bán</th>
                  <th className="p-2" />
                </tr>
              </thead>
              <tbody>
                {pricing.map((r) => (
                  <tr key={r.code} className={`border-t border-slate-100 ${r.active ? '' : 'opacity-50'}`}>
                    <td className="p-2 font-mono">{r.code}</td>
                    <td className="p-2 font-semibold">{r.name}</td>
                    <td className="p-2">{r.group}</td>
                    <td className="p-2 text-right">{r.minutes ?? 'Theo tuyến'}</td>
                    <td className="p-2 text-right font-bold">{formatVnd(r.price)}</td>
                    <td className="p-2 text-right">{r.maxGuests}</td>
                    <td className="p-2">{r.active ? 'Đang bán' : 'Tạm ngừng'}</td>
                    <td className="p-2 text-right">
                      {canPrice && (
                        <button
                          type="button"
                          className={btn}
                          onClick={() =>
                            setPf({
                              code: r.code,
                              isNew: false,
                              name: r.name,
                              group: r.group,
                              minutes: r.minutes === null ? '' : String(r.minutes),
                              price: String(r.price),
                              maxGuests: String(r.maxGuests),
                              active: r.active,
                              reason: '',
                            })
                          }
                        >
                          Sửa
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <p className="p-3 text-[11px] text-slate-500">
            Đổi giá chỉ áp dụng cho đơn bán sau đó; đơn cũ giữ số tiền đã chốt. Sửa giá cần MFA và ghi lý do.
          </p>
        </section>
      )}

      <Modal
        open={sf !== null}
        onClose={() => setSf(null)}
        title={sf?.isNew ? 'Thêm nhân sự' : `Sửa ${sf?.code ?? ''}`}
      >
        {sf && (
          <div className="space-y-2">
            <input
              className={field}
              placeholder="Họ tên"
              value={sf.name}
              onChange={(e) => setSf({ ...sf, name: e.target.value })}
            />
            <input
              className={field}
              placeholder="Số điện thoại"
              inputMode="tel"
              value={sf.phone}
              onChange={(e) => setSf({ ...sf, phone: e.target.value })}
            />
            <input
              className={field}
              placeholder="Phòng ban"
              value={sf.dept}
              onChange={(e) => setSf({ ...sf, dept: e.target.value })}
            />
            <input
              className={field}
              placeholder="Chức danh"
              value={sf.title}
              onChange={(e) => setSf({ ...sf, title: e.target.value })}
            />
            <select
              aria-label="Vai trò"
              className={field}
              value={sf.role}
              onChange={(e) => setSf({ ...sf, role: e.target.value })}
            >
              {ROLES.map((r) => (
                <option key={r.key} value={r.key}>
                  {r.label}
                </option>
              ))}
            </select>
            <select
              aria-label="Giới tính"
              className={field}
              value={sf.gender}
              onChange={(e) => setSf({ ...sf, gender: e.target.value as StaffForm['gender'] })}
            >
              <option value="">Chọn giới tính (anh / chị)…</option>
              <option value="nam">Anh (nam)</option>
              <option value="nu">Chị (nữ)</option>
            </select>
            {sf.role === 'lai_xe' && (
              <div className="grid grid-cols-2 gap-2">
                <select
                  aria-label="Tổ"
                  className={field}
                  value={sf.team}
                  onChange={(e) => setSf({ ...sf, team: e.target.value })}
                >
                  <option value="">Chưa chia tổ</option>
                  {TEAMS.map((t) => (
                    <option key={t}>{t}</option>
                  ))}
                </select>
                <label className="flex items-center gap-2 text-sm">
                  <input
                    type="checkbox"
                    checked={sf.leader}
                    onChange={(e) => setSf({ ...sf, leader: e.target.checked })}
                  />{' '}
                  Tổ trưởng
                </label>
              </div>
            )}
            {sf.role === 'ctv' && (
              <input
                className={field}
                placeholder="Hoa hồng mỗi xe (đ)"
                inputMode="numeric"
                value={sf.rate}
                onChange={(e) => setSf({ ...sf, rate: e.target.value })}
              />
            )}
            <p className="text-[11px] text-slate-500">Thêm người xong, máy chủ sinh mã kích hoạt 6 số.</p>
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setSf(null)}>
                Hủy
              </button>
              <button type="button" className={gold} disabled={pending} onClick={saveStaff}>
                Lưu
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal
        open={lock !== null}
        onClose={() => setLock(null)}
        title={lock?.active ? `Mở khoá ${lock?.s.name}` : `Khoá ${lock?.s.name ?? ''}`}
      >
        <div className="space-y-3">
          <p className="text-xs text-slate-600">
            Khoá không xoá nhân sự; tài khoản mất quyền ngay. Ghi lý do:
          </p>
          <textarea className={field} rows={3} value={reason} onChange={(e) => setReason(e.target.value)} />
          <div className="flex justify-end gap-2">
            <button type="button" className={btn} onClick={() => setLock(null)}>
              Hủy
            </button>
            <button
              type="button"
              className={gold}
              disabled={pending}
              onClick={() =>
                lock &&
                run(
                  setStaffActiveAction({ code: lock.s.code, active: lock.active, reason }),
                  () => (lock.active ? 'Đã mở khoá' : 'Đã khoá'),
                  () => setLock(null),
                )
              }
            >
              Xác nhận
            </button>
          </div>
        </div>
      </Modal>

      <Modal open={pwd !== null} onClose={() => setPwd(null)} title={`Cấp lại mật khẩu — ${pwd?.name ?? ''}`}>
        <div className="space-y-3">
          <p className="text-xs text-slate-600">
            Dùng khi quên mật khẩu hoặc mất điện thoại xác thực 2 lớp. Mật khẩu cũ bị xoá ngay; nhân viên kích
            hoạt lại bằng mã mới và tự đặt mật khẩu.
          </p>
          <textarea
            className={field}
            rows={2}
            placeholder="Lý do (bắt buộc)"
            value={reason}
            onChange={(e) => setReason(e.target.value)}
          />
          <div className="flex justify-end gap-2">
            <button type="button" className={btn} onClick={() => setPwd(null)}>
              Đóng
            </button>
            <button
              type="button"
              className={gold}
              disabled={pending || reason.trim().length < 3}
              onClick={() =>
                pwd &&
                run(
                  resetAccountAction({ code: pwd.code, reason }),
                  () => 'Đã xoá mật khẩu cũ. Lấy mã mới đưa cho nhân viên',
                  () => {
                    setPwd(null)
                    setCodeView({ s: pwd, code: null })
                    router.refresh()
                  },
                )
              }
            >
              Cấp lại
            </button>
          </div>
        </div>
      </Modal>

      <Modal
        open={codeView !== null}
        onClose={() => setCodeView(null)}
        title={`Mã kích hoạt — ${codeView?.s.name ?? ''}`}
      >
        {codeView && (
          <div className="space-y-3">
            {codeView.code ? (
              <>
                <p className="text-center text-3xl font-extrabold tracking-widest">{codeView.code}</p>
                <p className="text-xs text-rose-700">
                  Chỉ hiện một lần. Đọc cho nhân viên ngay; đóng hộp thoại là không xem lại được.
                </p>
              </>
            ) : (
              <p className="text-xs text-slate-600">
                Mã chỉ xem được một lần, mỗi lần xem được ghi nhật ký. Nếu đã xem rồi, bấm "Cấp lại mã".
              </p>
            )}
            <div className="flex justify-end gap-2">
              <button
                type="button"
                className={btn}
                disabled={pending}
                onClick={() =>
                  run(
                    resetActivationAction({ code: codeView.s.code }),
                    () => 'Đã cấp mã mới, bấm "Xem mã" để lấy',
                    () => setCodeView({ s: codeView.s, code: null }),
                  )
                }
              >
                Cấp lại mã
              </button>
              {!codeView.code && (
                <button
                  type="button"
                  className={gold}
                  disabled={pending}
                  onClick={() =>
                    run(
                      viewActivationCodeAction({ code: codeView.s.code }),
                      () => 'Đã lấy mã',
                      (d) => setCodeView({ s: codeView.s, code: d.code }),
                    )
                  }
                >
                  Xem mã
                </button>
              )}
            </div>
          </div>
        )}
      </Modal>

      <Modal
        open={pf !== null}
        onClose={() => setPf(null)}
        title={pf?.isNew ? 'Thêm gói' : `Sửa gói ${pf?.code ?? ''}`}
      >
        {pf && (
          <div className="space-y-2">
            {pf.isNew && (
              <input
                className={field}
                placeholder="Mã gói (T09)"
                value={pf.code}
                onChange={(e) => setPf({ ...pf, code: e.target.value.toUpperCase() })}
              />
            )}
            <input
              className={field}
              placeholder="Tên gói / lộ trình"
              value={pf.name}
              onChange={(e) => setPf({ ...pf, name: e.target.value })}
            />
            <div className="grid grid-cols-2 gap-2">
              <input
                className={field}
                placeholder="Nhóm"
                value={pf.group}
                onChange={(e) => setPf({ ...pf, group: e.target.value })}
              />
              <input
                className={field}
                placeholder="Số phút (trống = theo tuyến)"
                inputMode="numeric"
                value={pf.minutes}
                onChange={(e) => setPf({ ...pf, minutes: e.target.value })}
              />
              <input
                className={field}
                placeholder="Giá mỗi xe (đ)"
                inputMode="numeric"
                value={pf.price}
                onChange={(e) => setPf({ ...pf, price: e.target.value })}
              />
              <input
                className={field}
                placeholder="Khách tối đa"
                inputMode="numeric"
                value={pf.maxGuests}
                onChange={(e) => setPf({ ...pf, maxGuests: e.target.value })}
              />
            </div>
            <label className="flex items-center gap-2 text-sm">
              <input
                type="checkbox"
                checked={pf.active}
                onChange={(e) => setPf({ ...pf, active: e.target.checked })}
              />{' '}
              Đang bán
            </label>
            <textarea
              className={field}
              rows={2}
              placeholder="Lý do sửa (bắt buộc)"
              value={pf.reason}
              onChange={(e) => setPf({ ...pf, reason: e.target.value })}
            />
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setPf(null)}>
                Hủy
              </button>
              <button type="button" className={gold} disabled={pending} onClick={savePrice}>
                Lưu
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={cfg !== null} onClose={() => setCfg(null)} title="Cấu hình chấm công">
        {cfg && (
          <div className="space-y-2">
            <label className="block text-xs">
              Giờ vào ca
              <input
                className={field}
                type="time"
                value={cfg.start}
                onChange={(e) => setCfg({ ...cfg, start: e.target.value })}
              />
            </label>
            <label className="block text-xs">
              Cho phép trễ (phút)
              <input
                className={field}
                inputMode="numeric"
                value={cfg.grace}
                onChange={(e) => setCfg({ ...cfg, grace: e.target.value })}
              />
            </label>
            <label className="block text-xs">
              Bán kính điểm danh (m)
              <input
                className={field}
                inputMode="numeric"
                value={cfg.radius}
                onChange={(e) => setCfg({ ...cfg, radius: e.target.value })}
              />
            </label>
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setCfg(null)}>
                Hủy
              </button>
              <button
                type="button"
                className={gold}
                disabled={pending}
                onClick={() =>
                  run(
                    saveAttendanceSettingsAction({
                      start: cfg.start,
                      grace: num(cfg.grace),
                      radius: num(cfg.radius),
                    }),
                    () => 'Đã lưu cấu hình',
                    () => setCfg(null),
                  )
                }
              >
                Lưu
              </button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
