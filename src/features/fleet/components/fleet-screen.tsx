'use client'

import { useMemo, useState, useTransition } from 'react'
import { safeAction } from '@/shared/errors'
import { useLiveRefresh } from '@/shared/lib/live-refresh'
import { Modal } from '@/shared/ui/modal'
import { useToast } from '@/shared/ui/toast'
import {
  importVehiclesAction,
  retireVehicleAction,
  saveVehicleAction,
  setVehicleStatusAction,
} from '../actions'
import {
  batteryColor,
  EDITABLE_STATUSES,
  type FleetCar,
  fleetCsv,
  parseBulk,
  statusTone,
} from '../domain/fleet'
import { GpsMap } from './gps-map'

type Props = {
  cars: FleetCar[]
  drivers: string[]
  canEdit: boolean
  canSetStatus: boolean
  canGps: boolean
}

const field = 'w-full px-3 py-2 rounded-lg border border-slate-300 text-sm bg-white'
type Form = {
  code: string
  isNew: boolean
  plate: string
  seats: string
  status: string
  driver: string
  note: string
  nextMaint: string
}
const emptyForm: Form = {
  code: '',
  isNew: true,
  plate: '',
  seats: '7',
  status: 'Sẵn sàng',
  driver: '',
  note: '',
  nextMaint: '',
}

/** Đội xe (M08): thẻ xe, lọc trạng thái, thêm/sửa, nhập nhiều, ngừng xe, tải CSV, bản đồ GPS. */
export function FleetScreen({ cars, drivers, canEdit, canSetStatus, canGps }: Props) {
  const toast = useToast()
  // Lái xe nhận xe / báo trả khách thì tên tài xế, vị trí xe tự cập nhật, khỏi bấm tải lại
  useLiveRefresh(15000, { pulse: true })
  const [pending, start] = useTransition()
  const [filter, setFilter] = useState('ALL')
  const [form, setForm] = useState<Form | null>(null)
  const [bulk, setBulk] = useState<string | null>(null)
  const [retiring, setRetiring] = useState<FleetCar | null>(null)
  const [reason, setReason] = useState('')

  const active = cars.filter((c) => c.status !== 'Ngừng')
  const list = useMemo(
    () => cars.filter((c) => (filter === 'ALL' ? c.status !== 'Ngừng' : c.status === filter)),
    [cars, filter],
  )
  const bulkParsed = bulk === null ? null : parseBulk(bulk)

  function openEdit(c: FleetCar) {
    setForm({
      code: c.code,
      isNew: false,
      plate: c.plate,
      seats: String(c.seats),
      status: (EDITABLE_STATUSES as readonly string[]).includes(c.status) ? c.status : 'Sẵn sàng',
      driver: c.driver,
      note: c.note,
      nextMaint: c.nextMaint,
    })
  }

  function submitForm() {
    if (!form) return
    const f = form
    start(async () => {
      const res = await safeAction(
        saveVehicleAction({
          code: f.code,
          isNew: f.isNew,
          plate: f.plate,
          seats: Number.parseInt(f.seats, 10) || 0,
          status: f.status,
          driver: f.driver,
          note: f.note,
          nextMaint: f.nextMaint,
        }),
      )
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(f.isNew ? `Đã thêm xe ${res.data.code}` : `Đã cập nhật xe ${res.data.code}`, 'success')
      setForm(null)
    })
  }

  function setStatus(c: FleetCar, status: string) {
    start(async () => {
      const res = await safeAction(setVehicleStatusAction({ code: c.code, status }))
      toast(res.ok ? `Xe ${c.code} đã chuyển sang: ${status}` : res.error, res.ok ? 'success' : 'warning')
    })
  }

  function doRetire() {
    if (!retiring) return
    const c = retiring
    start(async () => {
      const res = await safeAction(retireVehicleAction({ code: c.code, reason: reason.trim() }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(`Đã ngừng xe ${c.code}`, 'success')
      setRetiring(null)
      setReason('')
    })
  }

  function doImport() {
    if (!bulkParsed || bulkParsed.rows.length === 0) return
    start(async () => {
      const res = await safeAction(importVehiclesAction({ rows: bulkParsed.rows }))
      if (!res.ok) {
        toast(res.error, 'error')
        return
      }
      toast(
        `Đã thêm ${res.data.added} xe${res.data.skipped ? `, bỏ qua ${res.data.skipped} xe trùng số hiệu` : ''}`,
        'success',
      )
      setBulk(null)
    })
  }

  function downloadCsv() {
    const url = URL.createObjectURL(new Blob([fleetCsv(active)], { type: 'text/csv;charset=utf-8' }))
    const a = document.createElement('a')
    a.href = url
    a.download = 'danh_sach_xe_hoang_thanh.csv'
    a.click()
    setTimeout(() => URL.revokeObjectURL(url), 1000)
  }

  return (
    <div className="space-y-6">
      <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs flex flex-wrap items-center justify-between gap-3">
        <div>
          <h3 className="text-sm font-bold text-slate-900">
            Quản lý Đội xe điện Hoàng Thành ({active.length} xe)
          </h3>
          <p className="text-xs text-slate-500">
            Theo dõi mã xe, biển số, dung lượng pin, tài xế phụ trách, trạng thái hoạt động và lịch kiểm tra
            kỹ thuật
          </p>
        </div>
        <div className="flex items-center gap-2 flex-wrap">
          {canEdit && (
            <button
              type="button"
              onClick={() => setForm({ ...emptyForm })}
              className="px-3 py-1.5 rounded-lg text-xs font-bold text-imperial-900 gold-gradient"
            >
              + Thêm xe
            </button>
          )}
          {canEdit && (
            <button
              type="button"
              onClick={() => setBulk('')}
              className="px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50"
            >
              Nhập nhiều xe
            </button>
          )}
          <button
            type="button"
            onClick={downloadCsv}
            className="px-3 py-1.5 rounded-lg text-xs font-semibold border border-slate-300 bg-white hover:bg-slate-50"
          >
            Tải danh sách (.csv)
          </button>
          <select
            aria-label="Lọc trạng thái"
            value={filter}
            onChange={(e) => setFilter(e.target.value)}
            className="px-3 py-1.5 text-xs rounded-lg border border-slate-300 bg-white"
          >
            <option value="ALL">Tất cả trạng thái</option>
            <option value="Sẵn sàng">Sẵn sàng đón khách</option>
            <option value="Đang chạy">Đang chạy trên tuyến</option>
            <option value="Đang sạc">Đang sạc điện</option>
            <option value="Bảo trì">Đang bảo trì</option>
            <option value="Ngừng">Đã ngừng hoạt động</option>
          </select>
        </div>
      </div>

      {canGps && (
        <div className="bg-white rounded-xl border border-slate-200 shadow-xs overflow-hidden">
          <GpsMap cars={active} />
        </div>
      )}

      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4">
        {list.length === 0 && (
          <p className="col-span-full p-6 text-center text-xs text-slate-500 bg-white rounded-xl border border-slate-200">
            Không có xe nào ở trạng thái này.
          </p>
        )}
        {list.map((c) => (
          <div
            key={c.code}
            className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs space-y-3 flex flex-col justify-between"
          >
            <div className="space-y-2">
              <div className="flex items-center justify-between">
                <div className="flex items-center gap-2">
                  <span className="px-2.5 py-1 rounded-lg royal-gradient text-royalGold-400 font-bold text-xs">
                    {c.code}
                  </span>
                  <span className="text-xs font-bold text-slate-900">Xe điện {c.seats} chỗ</span>
                </div>
                <span
                  className={`px-2.5 py-0.5 rounded-full text-[11px] font-bold border ${statusTone(c.status)}`}
                >
                  {c.status}
                </span>
              </div>
              <div className="text-xs text-slate-700 space-y-1 pt-1">
                <div>
                  🔖 Biển số: <strong>{c.plate || 'Chưa cập nhật'}</strong>
                </div>
                <div>
                  👤 Tài xế: <strong>{c.driver || 'Chưa phân tài xế'}</strong>
                </div>
                <div>
                  📍 Vị trí: <strong>{c.location || '—'}</strong>
                </div>
                <div>
                  🔄 Số chuyến hôm nay: <strong>{c.tripsToday} chuyến</strong> · Bảo dưỡng:{' '}
                  {c.nextMaint || 'Chưa đặt lịch'}
                </div>
              </div>
              <div>
                <div className="flex justify-between text-[11px] mb-1">
                  <span className="text-slate-500">Dung lượng Pin điện</span>
                  <strong className="text-slate-800">{c.battery ?? '—'}%</strong>
                </div>
                <div className="w-full h-2 bg-slate-100 rounded-full overflow-hidden">
                  <div
                    className={`${batteryColor(c.battery)} h-full rounded-full`}
                    style={{ width: `${c.battery ?? 0}%` }}
                  />
                </div>
              </div>
              {c.note && (
                <p className="text-[11px] text-slate-500 italic bg-slate-50 p-2 rounded border border-slate-100">
                  {c.note}
                </p>
              )}
            </div>
            {canEdit && (
              <div className="pt-2 border-t border-slate-100 flex items-center gap-1.5 flex-wrap">
                <button
                  type="button"
                  onClick={() => openEdit(c)}
                  className="flex-1 py-1.5 px-2 rounded text-[11px] font-semibold bg-slate-100 text-slate-800 hover:bg-slate-200"
                >
                  Sửa
                </button>
                {c.status !== 'Ngừng' && (
                  <button
                    type="button"
                    onClick={() => {
                      setRetiring(c)
                      setReason('')
                    }}
                    className="py-1.5 px-2 rounded text-[11px] font-semibold text-rose-700 hover:bg-rose-50"
                  >
                    Ngừng xe
                  </button>
                )}
              </div>
            )}
            {canSetStatus && c.status !== 'Ngừng' && (
              <div className="flex items-center gap-1.5 flex-wrap">
                <button
                  type="button"
                  disabled={pending}
                  onClick={() => setStatus(c, 'Sẵn sàng')}
                  className="flex-1 py-1.5 px-2 rounded text-[11px] font-semibold bg-emerald-50 text-emerald-800 hover:bg-emerald-100"
                >
                  Sẵn sàng
                </button>
                <button
                  type="button"
                  disabled={pending}
                  onClick={() => setStatus(c, 'Đang sạc')}
                  className="flex-1 py-1.5 px-2 rounded text-[11px] font-semibold bg-amber-50 text-amber-800 hover:bg-amber-100"
                >
                  Sạc pin
                </button>
                <button
                  type="button"
                  disabled={pending}
                  onClick={() => setStatus(c, 'Bảo trì')}
                  className="flex-1 py-1.5 px-2 rounded text-[11px] font-semibold bg-rose-50 text-rose-800 hover:bg-rose-100"
                >
                  Bảo trì
                </button>
              </div>
            )}
          </div>
        ))}
      </div>

      <Modal
        open={form !== null}
        onClose={() => setForm(null)}
        title={form?.isNew ? 'Thêm xe mới' : `Sửa thông tin xe ${form?.code ?? ''}`}
      >
        {form && (
          <div className="space-y-3 text-sm">
            <label className="block text-xs font-bold text-slate-700" htmlFor="veh-code">
              Số hiệu xe
              <input
                id="veh-code"
                value={form.code}
                disabled={!form.isNew}
                maxLength={20}
                onChange={(e) => setForm({ ...form, code: e.target.value })}
                className={`${field} mt-1 disabled:bg-slate-100`}
              />
            </label>
            <label className="block text-xs font-bold text-slate-700" htmlFor="veh-plate">
              Biển số
              <input
                id="veh-plate"
                value={form.plate}
                maxLength={30}
                placeholder="VD: 75HC 00071"
                onChange={(e) => setForm({ ...form, plate: e.target.value })}
                className={`${field} mt-1`}
              />
            </label>
            <div className="grid grid-cols-2 gap-3">
              <label className="block text-xs font-bold text-slate-700" htmlFor="veh-seats">
                Số chỗ
                <input
                  id="veh-seats"
                  inputMode="numeric"
                  value={form.seats}
                  onChange={(e) => setForm({ ...form, seats: e.target.value.replace(/\D/g, '').slice(0, 2) })}
                  className={`${field} mt-1`}
                />
              </label>
              <label className="block text-xs font-bold text-slate-700" htmlFor="veh-status">
                Trạng thái
                <select
                  id="veh-status"
                  value={form.status}
                  onChange={(e) => setForm({ ...form, status: e.target.value })}
                  className={`${field} mt-1`}
                >
                  {EDITABLE_STATUSES.map((s) => (
                    <option key={s} value={s}>
                      {s}
                    </option>
                  ))}
                </select>
              </label>
            </div>
            <label className="block text-xs font-bold text-slate-700" htmlFor="veh-driver">
              Tài xế phụ trách
              <select
                id="veh-driver"
                value={form.driver}
                onChange={(e) => setForm({ ...form, driver: e.target.value })}
                className={`${field} mt-1`}
              >
                <option value="">— Chưa phân tài xế —</option>
                {drivers.map((d) => (
                  <option key={d} value={d}>
                    {d}
                  </option>
                ))}
              </select>
            </label>
            <label className="block text-xs font-bold text-slate-700" htmlFor="veh-maint">
              Ngày bảo dưỡng tới
              <input
                id="veh-maint"
                type="date"
                value={form.nextMaint}
                onChange={(e) => setForm({ ...form, nextMaint: e.target.value })}
                className={`${field} mt-1`}
              />
            </label>
            <label className="block text-xs font-bold text-slate-700" htmlFor="veh-note">
              Ghi chú
              <input
                id="veh-note"
                value={form.note}
                maxLength={300}
                onChange={(e) => setForm({ ...form, note: e.target.value })}
                className={`${field} mt-1`}
              />
            </label>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setForm(null)}
                className="flex-1 py-2.5 rounded-xl border border-slate-300 bg-white font-bold text-slate-700"
              >
                Hủy
              </button>
              <button
                type="button"
                disabled={pending || form.code.trim() === ''}
                onClick={submitForm}
                className="flex-[2] py-2.5 rounded-xl bg-imperial-700 text-white font-extrabold disabled:opacity-50"
              >
                {form.isNew ? 'Thêm xe' : 'Lưu thay đổi'}
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal
        open={bulk !== null}
        onClose={() => setBulk(null)}
        title="Nhập nhiều xe"
        subtitle="Chỉ THÊM xe mới, xe trùng số hiệu bị bỏ qua"
      >
        {bulk !== null && (
          <div className="space-y-3 text-sm">
            <label className="block text-xs font-bold text-slate-700" htmlFor="bulk-text">
              Mỗi dòng một xe: số hiệu, biển số, số chỗ
              <textarea
                id="bulk-text"
                rows={8}
                value={bulk}
                onChange={(e) => setBulk(e.target.value)}
                placeholder={'71, 75HC 00071, 7\n72, 75HC 00072, 7'}
                className={`${field} mt-1 font-mono`}
              />
            </label>
            {bulkParsed && (
              <p className="text-xs text-slate-600">
                Đọc được <b>{bulkParsed.rows.length}</b> xe
                {bulkParsed.invalid > 0 ? ` · ${bulkParsed.invalid} dòng sai số hiệu sẽ bị bỏ` : ''}.
              </p>
            )}
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setBulk(null)}
                className="flex-1 py-2.5 rounded-xl border border-slate-300 bg-white font-bold text-slate-700"
              >
                Hủy
              </button>
              <button
                type="button"
                disabled={pending || !bulkParsed || bulkParsed.rows.length === 0}
                onClick={doImport}
                className="flex-[2] py-2.5 rounded-xl bg-imperial-700 text-white font-extrabold disabled:opacity-50"
              >
                Thêm các xe này
              </button>
            </div>
          </div>
        )}
      </Modal>

      <Modal
        open={retiring !== null}
        onClose={() => setRetiring(null)}
        title={`Ngừng xe ${retiring?.code ?? ''}`}
      >
        {retiring && (
          <div className="space-y-3 text-sm">
            <p className="p-3 rounded-xl bg-rose-50 border border-rose-200 text-rose-800 text-xs font-semibold">
              Xe không bị xóa: chuyển sang "Ngừng" để giữ lịch sử chuyến. Không ngừng được xe đang chạy hoặc
              đang có lái xe giữ.
            </p>
            <label className="block text-xs font-bold text-slate-700" htmlFor="retire-reason">
              Lý do ngừng
              <input
                id="retire-reason"
                value={reason}
                maxLength={300}
                onChange={(e) => setReason(e.target.value)}
                placeholder="VD: bán xe, hỏng nặng không sửa"
                className={`${field} mt-1`}
              />
            </label>
            <div className="flex gap-2">
              <button
                type="button"
                onClick={() => setRetiring(null)}
                className="flex-1 py-2.5 rounded-xl border border-slate-300 bg-white font-bold text-slate-700"
              >
                Giữ xe
              </button>
              <button
                type="button"
                disabled={pending || reason.trim().length < 3}
                onClick={doRetire}
                className="flex-[2] py-2.5 rounded-xl bg-rose-600 text-white font-extrabold disabled:opacity-50"
              >
                Ngừng xe này
              </button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
