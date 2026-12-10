'use client'

import { useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { formatDateTime } from '@/shared/lib/format-datetime'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import {
  createFeedbackAction,
  getStaffPermsAction,
  handleFeedbackAction,
  saveBanksAction,
  saveGeneralAction,
  searchAuditAction,
  setOverrideAction,
  setRolePermAction,
} from '../actions'
import {
  type AuditRow,
  BANKS,
  type BankAccount,
  bankName,
  FEEDBACK_KINDS,
  FEEDBACK_STATUS,
  type Feedback,
  kindLabel,
  type Matrix,
  permResult,
  qrPreviewUrl,
  type SettingsData,
  type StaffPerms,
  starsText,
  statusLabel,
  summarizeChange,
} from '../domain/settings'

type StaffOpt = { code: string; name: string }
type Props = {
  settings: SettingsData | null
  matrix: Matrix | null
  feedback: Feedback[] | null
  staff: StaffOpt[]
  canRoles: boolean
  canBank: boolean
  canGeneral: boolean
  canAudit: boolean
  canQualityCreate: boolean
  canQualityManage: boolean
}

const field = 'w-full px-3 py-2 rounded-lg border border-slate-300 text-sm bg-white'
const btn = 'px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50'
const gold = 'px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient disabled:opacity-60'

/** Cài đặt (M13). Ẩn tab theo quyền chỉ là tiện; mọi thao tác ghi vào RPC có kiểm quyền + MFA. */
export function SettingsScreen(p: Props) {
  const toast = useToast()
  const [pending, start] = useTransition()
  const tabs = [
    ...(p.canRoles && p.matrix ? [{ key: 'roles', label: 'Phân quyền' }] : []),
    ...(p.canBank && p.settings ? [{ key: 'bank', label: 'Tài khoản ngân hàng' }] : []),
    ...(p.canGeneral && p.settings ? [{ key: 'general', label: 'Cấu hình chung' }] : []),
    ...(p.canAudit ? [{ key: 'audit', label: 'Nhật ký' }] : []),
    ...(p.feedback ? [{ key: 'quality', label: 'Chất lượng dịch vụ' }] : []),
  ]
  const [tab, setTab] = useState(tabs[0]?.key ?? 'roles')

  const run = <T,>(
    promise: Promise<{ ok: true; data: T } | { ok: false; error: string }>,
    msg: (d: T) => string,
    after?: (d: T) => void,
  ) =>
    start(async () => {
      const res = await safeAction(promise)
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(msg(res.data), 'success')
      after?.(res.data)
    })

  // ----- Phân quyền -----
  const [roleKey, setRoleKey] = useState('ke_toan')
  const [pending1, setPending1] = useState<{ role: string; perm: string; allow: boolean } | null>(null)
  const [reason, setReason] = useState('')
  const [who, setWho] = useState('')
  const [sp, setSp] = useState<StaffPerms | null>(null)
  const [ov, setOv] = useState<{ perm: string; effect: 'allow' | 'deny' | 'inherit' } | null>(null)

  function loadStaff(code: string) {
    setWho(code)
    setSp(null)
    if (!code) return
    run(
      getStaffPermsAction({ code }),
      () => 'Đã tải quyền',
      (d) => setSp(d),
    )
  }

  // ----- Ngân hàng -----
  const [banks, setBanks] = useState<BankAccount[]>(p.settings?.banks ?? [])
  // ----- Cấu hình chung -----
  const [gen, setGen] = useState({
    phone: p.settings?.general.complaintPhone ?? '',
    places: p.settings?.general.dropoffPlaces ?? '',
    grace: String(p.settings?.general.overtimeGrace ?? 10),
  })
  // ----- Nhật ký -----
  const [flt, setFlt] = useState({ tbl: '', key: '', actor: '', from: '', to: '' })
  const [audit, setAudit] = useState<AuditRow[] | null>(null)
  const [open, setOpen] = useState<number | null>(null)
  // ----- Chất lượng -----
  const [fb, setFb] = useState<{
    kind: string
    stars: string
    order: string
    vehicle: string
    driver: string
    content: string
  } | null>(null)
  const [hd, setHd] = useState<{ f: Feedback; status: string; resolution: string } | null>(null)

  const role = p.matrix?.roles.find((r) => r.key === roleKey)
  const modules = p.matrix ? [...new Set(p.matrix.permissions.map((x) => x.module))] : []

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

      {tab === 'roles' && p.matrix && (
        <div className="space-y-6">
          <section className="bg-white rounded-xl border border-slate-200 shadow-xs p-4 space-y-3">
            <div className="flex flex-wrap items-center gap-2 justify-between">
              <h4 className="text-sm font-bold">Ma trận vai trò × quyền</h4>
              <select
                aria-label="Chọn vai trò"
                className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
                value={roleKey}
                onChange={(e) => setRoleKey(e.target.value)}
              >
                {p.matrix.roles.map((r) => (
                  <option key={r.key} value={r.key}>
                    {r.name}
                    {r.locked ? ' (cố định)' : ''}
                  </option>
                ))}
              </select>
            </div>
            <p className="text-[11px] text-slate-500">
              Mỗi thay đổi cần lý do. Chỉ cấp được quyền mà chính bạn có; không sửa vai trò Giám đốc hay vai
              trò của mình.
            </p>
            {modules.map((m) => (
              <div key={m}>
                <p className="text-[11px] font-bold uppercase text-slate-500 mb-1">{m}</p>
                <div className="grid sm:grid-cols-2 gap-1">
                  {p.matrix?.permissions
                    .filter((x) => x.module === m)
                    .map((x) => {
                      const on = role?.perms.includes(x.key) ?? false
                      return (
                        <label key={x.key} className="flex items-center gap-2 text-xs">
                          <input
                            type="checkbox"
                            checked={on}
                            disabled={!role || role.locked || pending}
                            onChange={() => {
                              setPending1({ role: roleKey, perm: x.key, allow: !on })
                              setReason('')
                            }}
                          />
                          <span>
                            {x.name}
                            {x.sensitive && (
                              <span className="ml-1 text-[10px] text-rose-700">● nhạy cảm</span>
                            )}{' '}
                            <span className="font-mono text-slate-400">{x.key}</span>
                          </span>
                        </label>
                      )
                    })}
                </div>
              </div>
            ))}
          </section>

          <section className="bg-white rounded-xl border border-slate-200 shadow-xs p-4 space-y-3">
            <h4 className="text-sm font-bold">Quyền theo người (Kế thừa / Cho phép / Cấm)</h4>
            <select
              aria-label="Chọn nhân sự"
              className={field}
              value={who}
              onChange={(e) => loadStaff(e.target.value)}
            >
              <option value="">— Chọn nhân sự —</option>
              {p.staff.map((s) => (
                <option key={s.code} value={s.code}>
                  {s.name} ({s.code})
                </option>
              ))}
            </select>
            {sp && (
              <table className="w-full text-xs">
                <thead className="bg-slate-50 text-slate-500">
                  <tr>
                    <th className="text-left p-2">Quyền</th>
                    <th className="text-left p-2">Riêng</th>
                    <th className="text-left p-2">Kết quả</th>
                    <th className="p-2" />
                  </tr>
                </thead>
                <tbody>
                  {p.matrix.permissions.map((x) => {
                    const o = sp.overrides[x.key]
                    const roleOn = p.matrix?.roles.find((r) => r.key === sp.role)?.perms ?? []
                    const res = permResult(x.key, roleOn, o)
                    const eff = sp.effective.includes(x.key)
                    return (
                      <tr key={x.key} className="border-t border-slate-100">
                        <td className="p-2">
                          {x.name} <span className="font-mono text-slate-400">{x.key}</span>
                        </td>
                        <td className="p-2">
                          {o === 'allow' ? 'Cho phép' : o === 'deny' ? 'Cấm' : 'Kế thừa'}
                        </td>
                        <td className={`p-2 font-semibold ${eff ? 'text-emerald-700' : 'text-slate-500'}`}>
                          {eff ? 'Được' : 'Không'}{' '}
                          <span className="font-normal text-slate-400">({res.why})</span>
                        </td>
                        <td className="p-2 text-right whitespace-nowrap space-x-1">
                          {(['inherit', 'allow', 'deny'] as const)
                            .filter((e) => e !== (o ?? 'inherit'))
                            .map((e) => (
                              <button
                                key={e}
                                type="button"
                                className={btn}
                                onClick={() => {
                                  setOv({ perm: x.key, effect: e })
                                  setReason('')
                                }}
                              >
                                {e === 'inherit' ? 'Kế thừa' : e === 'allow' ? 'Cho phép' : 'Cấm'}
                              </button>
                            ))}
                        </td>
                      </tr>
                    )
                  })}
                </tbody>
              </table>
            )}
          </section>
        </div>
      )}

      {tab === 'bank' && p.settings && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs p-4 space-y-3">
          <div className="flex items-center justify-between">
            <h4 className="text-sm font-bold">
              Tài khoản nhận chuyển khoản (in mã VietQR trên vé, phiếu thu)
            </h4>
            <button
              type="button"
              className={btn}
              disabled={banks.length >= 5}
              onClick={() =>
                setBanks([...banks, { bankCode: 'BIDV', acc: '', name: '', isDefault: banks.length === 0 }])
              }
            >
              + Thêm tài khoản
            </button>
          </div>
          <p className="text-[11px] text-slate-500">Số tài khoản do người có quyền tự nhập. Lưu cần MFA.</p>
          {banks.map((b, i) => {
            const qr = qrPreviewUrl(b)
            return (
              <div
                // biome-ignore lint/suspicious/noArrayIndexKey: dòng đang soạn chưa có id
                key={i}
                className="grid sm:grid-cols-[8rem_1fr_1fr_auto_auto] gap-2 items-center border border-slate-200 rounded-lg p-2"
              >
                <select
                  aria-label="Ngân hàng"
                  className={field}
                  value={b.bankCode}
                  onChange={(e) =>
                    setBanks(banks.map((x, j) => (j === i ? { ...x, bankCode: e.target.value } : x)))
                  }
                >
                  {BANKS.map((x) => (
                    <option key={x[0]} value={x[0]}>
                      {x[1]}
                    </option>
                  ))}
                </select>
                <input
                  className={field}
                  placeholder="Số tài khoản"
                  inputMode="numeric"
                  value={b.acc}
                  onChange={(e) =>
                    setBanks(
                      banks.map((x, j) => (j === i ? { ...x, acc: e.target.value.replace(/\D/g, '') } : x)),
                    )
                  }
                />
                <input
                  className={field}
                  placeholder="Tên chủ tài khoản"
                  value={b.name}
                  onChange={(e) =>
                    setBanks(banks.map((x, j) => (j === i ? { ...x, name: e.target.value } : x)))
                  }
                />
                <label className="flex items-center gap-1 text-xs">
                  <input
                    type="radio"
                    name="bank-default"
                    checked={b.isDefault}
                    onChange={() => setBanks(banks.map((x, j) => ({ ...x, isDefault: j === i })))}
                  />{' '}
                  Mặc định
                </label>
                <button
                  type="button"
                  className={`${btn} text-rose-700`}
                  onClick={() => {
                    const rest = banks.filter((_, j) => j !== i)
                    setBanks(
                      rest.length && !rest.some((x) => x.isDefault)
                        ? rest.map((x, j) => ({ ...x, isDefault: j === 0 }))
                        : rest,
                    )
                  }}
                >
                  Bỏ
                </button>
                {qr && (
                  <div className="sm:col-span-5 flex items-center gap-3 text-[11px] text-slate-500">
                    {/* biome-ignore lint/performance/noImgElement: xem thử QR từ dịch vụ ngoài */}
                    <img
                      src={qr}
                      alt={`QR ${bankName(b.bankCode)}`}
                      width={96}
                      height={96}
                      referrerPolicy="no-referrer"
                    />
                    <span>Xem thử mã QR {bankName(b.bankCode)}</span>
                  </div>
                )}
              </div>
            )
          })}
          <div className="flex justify-end">
            <button
              type="button"
              className={gold}
              disabled={pending}
              onClick={() => run(saveBanksAction({ accounts: banks }), () => 'Đã lưu tài khoản ngân hàng')}
            >
              Lưu
            </button>
          </div>
        </section>
      )}

      {tab === 'general' && p.settings && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs p-4 space-y-3 max-w-xl">
          <h4 className="text-sm font-bold">Cấu hình chung</h4>
          <label className="block text-xs">
            Số điện thoại khiếu nại (in trên vé)
            <input
              className={field}
              inputMode="tel"
              value={gen.phone}
              onChange={(e) => setGen({ ...gen, phone: e.target.value })}
            />
          </label>
          <label className="block text-xs">
            Điểm trả khách (ngăn cách bằng dấu |)
            <textarea
              className={field}
              rows={2}
              value={gen.places}
              onChange={(e) => setGen({ ...gen, places: e.target.value })}
            />
          </label>
          <label className="block text-xs">
            Ngưỡng miễn bù giờ (phút): quá ≤ ngưỡng thì không tính tiền
            <input
              className={field}
              inputMode="numeric"
              value={gen.grace}
              onChange={(e) => setGen({ ...gen, grace: e.target.value })}
            />
          </label>
          <p className="text-[11px] text-slate-500">
            Giờ vào ca, cho phép trễ, bán kính điểm danh chỉnh ở Nhân sự → Chấm công → Cấu hình.
          </p>
          <div className="flex justify-end">
            <button
              type="button"
              className={gold}
              disabled={pending}
              onClick={() =>
                run(
                  saveGeneralAction({
                    complaintPhone: gen.phone,
                    dropoffPlaces: gen.places,
                    overtimeGrace: Number(gen.grace),
                  }),
                  () => 'Đã lưu cấu hình',
                )
              }
            >
              Lưu
            </button>
          </div>
        </section>
      )}

      {tab === 'audit' && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
          <div className="p-4 flex flex-wrap gap-2 items-end border-b border-slate-100">
            <input
              className="px-2 py-1.5 text-xs rounded-lg border border-slate-300"
              placeholder="Bảng (orders…)"
              value={flt.tbl}
              onChange={(e) => setFlt({ ...flt, tbl: e.target.value })}
            />
            <input
              className="px-2 py-1.5 text-xs rounded-lg border border-slate-300"
              placeholder="Mã (HD-…, NS-…)"
              value={flt.key}
              onChange={(e) => setFlt({ ...flt, key: e.target.value })}
            />
            <input
              className="px-2 py-1.5 text-xs rounded-lg border border-slate-300"
              placeholder="Người làm (NS-…)"
              value={flt.actor}
              onChange={(e) => setFlt({ ...flt, actor: e.target.value })}
            />
            <input
              type="date"
              aria-label="Từ ngày"
              className="px-2 py-1.5 text-xs rounded-lg border border-slate-300"
              value={flt.from}
              onChange={(e) => setFlt({ ...flt, from: e.target.value })}
            />
            <input
              type="date"
              aria-label="Đến ngày"
              className="px-2 py-1.5 text-xs rounded-lg border border-slate-300"
              value={flt.to}
              onChange={(e) => setFlt({ ...flt, to: e.target.value })}
            />
            <button
              type="button"
              className={gold}
              disabled={pending}
              onClick={() =>
                run(
                  searchAuditAction(flt),
                  (d) => `${d.length} dòng`,
                  (d) => setAudit(d),
                )
              }
            >
              Tìm
            </button>
          </div>
          <p className="px-4 pt-2 text-[11px] text-slate-500">
            Tối đa 100 dòng mới nhất. SĐT được che, số tài khoản ngân hàng không hiển thị.
          </p>
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead className="bg-slate-50 text-slate-500">
                <tr>
                  <th className="text-left p-2">Giờ</th>
                  <th className="text-left p-2">Người làm</th>
                  <th className="text-left p-2">Bảng / mã</th>
                  <th className="text-left p-2">Thao tác</th>
                  <th className="text-left p-2">Thay đổi</th>
                </tr>
              </thead>
              <tbody>
                {(audit ?? []).length === 0 && (
                  <tr>
                    <td colSpan={5} className="p-4 text-center text-slate-500">
                      {audit ? 'Không có dòng nào' : 'Bấm Tìm để xem nhật ký'}
                    </td>
                  </tr>
                )}
                {(audit ?? []).map((r) => (
                  <tr key={r.id} className="border-t border-slate-100 align-top">
                    <td className="p-2 whitespace-nowrap">{formatDateTime(r.at)}</td>
                    <td className="p-2">
                      {r.actorName || r.actor || 'Hệ thống'}
                      <span className="block text-slate-500">{r.role}</span>
                    </td>
                    <td className="p-2">
                      <span className="font-mono">{r.tbl}</span>
                      <span className="block text-slate-500">{r.key}</span>
                    </td>
                    <td className="p-2">{r.op}</td>
                    <td className="p-2 max-w-md">
                      <button
                        type="button"
                        className="text-left text-slate-700"
                        onClick={() => setOpen(open === r.id ? null : r.id)}
                      >
                        {open === r.id ? (
                          <pre className="whitespace-pre-wrap text-[11px]">
                            {JSON.stringify({ truoc: r.old, sau: r.nu }, null, 1)}
                          </pre>
                        ) : (
                          <span className="line-clamp-2">{summarizeChange(r.old, r.nu) || '—'}</span>
                        )}
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </section>
      )}

      {tab === 'quality' && p.feedback && (
        <section className="bg-white rounded-xl border border-slate-200 shadow-xs">
          <div className="p-4 flex items-center justify-between border-b border-slate-100">
            <h4 className="text-sm font-bold">Chất lượng dịch vụ ({p.feedback.length})</h4>
            {p.canQualityCreate && (
              <button
                type="button"
                className={gold}
                onClick={() =>
                  setFb({ kind: 'gop_y', stars: '', order: '', vehicle: '', driver: '', content: '' })
                }
              >
                + Ghi phản hồi
              </button>
            )}
          </div>
          <ul className="divide-y divide-slate-100">
            {p.feedback.length === 0 && (
              <li className="p-4 text-center text-xs text-slate-500">Chưa có phản hồi</li>
            )}
            {p.feedback.map((f) => (
              <li key={f.id} className="p-3 text-xs space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-bold">{kindLabel(f.kind)}</span>
                  {f.stars !== null && <span className="text-amber-500">{starsText(f.stars)}</span>}
                  <span
                    className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${f.status === 'da_xu_ly' ? 'bg-emerald-100 text-emerald-800' : f.status === 'dang_xu_ly' ? 'bg-amber-100 text-amber-800' : 'bg-rose-100 text-rose-800'}`}
                  >
                    {statusLabel(f.status)}
                  </span>
                  <span className="text-slate-500">
                    {formatDateTime(f.at)} · {f.by}
                  </span>
                  {f.order && <span className="font-mono">{f.order}</span>}
                  {f.vehicle && <span>Xe {f.vehicle}</span>}
                  {f.driverName && <span>Lái xe {f.driverName}</span>}
                </div>
                <p>{f.content}</p>
                {f.resolution && (
                  <p className="text-slate-500">
                    Xử lý: {f.resolution} ({f.handledBy}, {formatDateTime(f.handledAt)})
                  </p>
                )}
                {p.canQualityManage && (
                  <button
                    type="button"
                    className={btn}
                    onClick={() =>
                      setHd({
                        f,
                        status: f.status === 'moi' ? 'dang_xu_ly' : f.status,
                        resolution: f.resolution,
                      })
                    }
                  >
                    Xử lý
                  </button>
                )}
              </li>
            ))}
          </ul>
        </section>
      )}

      <Modal
        open={pending1 !== null}
        onClose={() => setPending1(null)}
        title={pending1?.allow ? 'Cấp quyền cho vai trò' : 'Thu hồi quyền của vai trò'}
      >
        {pending1 && (
          <div className="space-y-3">
            <p className="text-xs">
              <b>{pending1.perm}</b> · vai trò <b>{pending1.role}</b>
            </p>
            <textarea
              className={field}
              rows={3}
              placeholder="Lý do (bắt buộc)"
              value={reason}
              onChange={(e) => setReason(e.target.value)}
            />
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setPending1(null)}>
                Hủy
              </button>
              <button
                type="button"
                className={gold}
                disabled={pending}
                onClick={() =>
                  run(
                    setRolePermAction({ ...pending1, reason }),
                    () => 'Đã đổi phân quyền (hiệu lực ngay)',
                    () => setPending1(null),
                  )
                }
              >
                Xác nhận
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={ov !== null} onClose={() => setOv(null)} title="Quyền riêng của nhân sự">
        {ov && (
          <div className="space-y-3">
            <p className="text-xs">
              <b>{ov.perm}</b> →{' '}
              <b>{ov.effect === 'inherit' ? 'Kế thừa' : ov.effect === 'allow' ? 'Cho phép' : 'Cấm'}</b>
            </p>
            <textarea
              className={field}
              rows={3}
              placeholder="Lý do (bắt buộc)"
              value={reason}
              onChange={(e) => setReason(e.target.value)}
            />
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setOv(null)}>
                Hủy
              </button>
              <button
                type="button"
                className={gold}
                disabled={pending}
                onClick={() =>
                  run(
                    setOverrideAction({ code: who, perm: ov.perm, effect: ov.effect, reason }),
                    () => 'Đã đổi quyền riêng',
                    () => {
                      setOv(null)
                      loadStaff(who)
                    },
                  )
                }
              >
                Xác nhận
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={fb !== null} onClose={() => setFb(null)} title="Ghi phản hồi chất lượng dịch vụ">
        {fb && (
          <div className="space-y-2">
            <div className="grid grid-cols-2 gap-2">
              <select
                aria-label="Loại"
                className={field}
                value={fb.kind}
                onChange={(e) => setFb({ ...fb, kind: e.target.value })}
              >
                {FEEDBACK_KINDS.map((k) => (
                  <option key={k.key} value={k.key}>
                    {k.label}
                  </option>
                ))}
              </select>
              <select
                aria-label="Số sao"
                className={field}
                value={fb.stars}
                onChange={(e) => setFb({ ...fb, stars: e.target.value })}
              >
                <option value="">Không đánh giá sao</option>
                {[5, 4, 3, 2, 1].map((n) => (
                  <option key={n} value={n}>
                    {n} sao
                  </option>
                ))}
              </select>
              <input
                className={field}
                placeholder="Mã đơn (HD-…)"
                value={fb.order}
                onChange={(e) => setFb({ ...fb, order: e.target.value })}
              />
              <input
                className={field}
                placeholder="Xe"
                value={fb.vehicle}
                onChange={(e) => setFb({ ...fb, vehicle: e.target.value })}
              />
              <input
                className={field}
                placeholder="Mã lái xe (NS-…)"
                value={fb.driver}
                onChange={(e) => setFb({ ...fb, driver: e.target.value })}
              />
            </div>
            <textarea
              className={field}
              rows={3}
              placeholder="Nội dung (không ghi SĐT khách)"
              value={fb.content}
              onChange={(e) => setFb({ ...fb, content: e.target.value })}
            />
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setFb(null)}>
                Hủy
              </button>
              <button
                type="button"
                className={gold}
                disabled={pending}
                onClick={() =>
                  run(
                    createFeedbackAction({ ...fb, stars: fb.stars ? Number(fb.stars) : null }),
                    () => 'Đã ghi phản hồi',
                    () => setFb(null),
                  )
                }
              >
                Lưu
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal open={hd !== null} onClose={() => setHd(null)} title="Xử lý phản hồi">
        {hd && (
          <div className="space-y-2">
            <p className="text-xs">{hd.f.content}</p>
            <select
              aria-label="Trạng thái"
              className={field}
              value={hd.status}
              onChange={(e) => setHd({ ...hd, status: e.target.value })}
            >
              {FEEDBACK_STATUS.map((s) => (
                <option key={s.key} value={s.key}>
                  {s.label}
                </option>
              ))}
            </select>
            <textarea
              className={field}
              rows={3}
              placeholder="Cách xử lý (bắt buộc khi Đã xử lý)"
              value={hd.resolution}
              onChange={(e) => setHd({ ...hd, resolution: e.target.value })}
            />
            <div className="flex justify-end gap-2">
              <button type="button" className={btn} onClick={() => setHd(null)}>
                Hủy
              </button>
              <button
                type="button"
                className={gold}
                disabled={pending}
                onClick={() =>
                  run(
                    handleFeedbackAction({ id: hd.f.id, status: hd.status, resolution: hd.resolution }),
                    () => 'Đã cập nhật',
                    () => setHd(null),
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
