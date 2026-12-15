/** Luật hiển thị Nhân sự, Chấm công, Bảng giá. Thuần (AGENTS 3). Khoảng cách / giờ trễ / mã kích hoạt do máy chủ tính. */

export const ROLES = [
  { key: 'giam_doc', label: 'Ban Giám đốc' },
  { key: 'dieu_hanh', label: 'Điều hành' },
  { key: 'ke_toan', label: 'Kế toán' },
  { key: 'ban_ve', label: 'Nhân viên Bán vé' },
  { key: 'lai_xe', label: 'Lái xe' },
  { key: 'kinh_doanh', label: 'Kinh doanh' },
  { key: 'ctv', label: 'Cộng tác viên' },
  { key: 'ky_thuat', label: 'Kỹ thuật' },
] as const
export const TEAMS = ['Tổ anh An', 'Tổ anh Lâm'] as const
export const roleLabel = (key: string): string => ROLES.find((r) => r.key === key)?.label ?? key

export type StaffRow = {
  code: string
  name: string
  phone: string
  dept: string
  title: string
  role: string
  team: string
  gender: 'nam' | 'nu' | null
  leader: boolean
  active: boolean
  activated: boolean
  codeShown: boolean
  rate: number
}

export type PriceRow = {
  code: string
  name: string
  group: string
  minutes: number | null
  price: number
  maxGuests: number
  active: boolean
}

export type AttDay = {
  code: string
  name: string
  role: string
  team: string
  vao: string | null
  ra: string | null
  place: string
  distanceM: number | null
  lateMin: number
}
export type AttMonth = { code: string; name: string; days: number; lateDays: number; lateMin: number }
export type AttReport = {
  day: string
  start: string
  grace: number
  radius: number
  rows: AttDay[]
  month: AttMonth[]
}

export type AttStatus = 'dung_gio' | 'tre' | 'chua'
export const attStatus = (r: AttDay): AttStatus => (!r.vao ? 'chua' : r.lateMin > 0 ? 'tre' : 'dung_gio')
export const ATT_TEXT: Record<AttStatus, string> = {
  dung_gio: 'Đúng giờ',
  tre: 'Trễ',
  chua: 'Chưa điểm danh',
}
export const statusText = (r: AttDay): string =>
  attStatus(r) === 'tre' ? `Trễ ${r.lateMin} phút` : ATT_TEXT[attStatus(r)]

/** Chống công thức Excel: ô bắt đầu bằng = + - @ hoặc tab/CR được đặt dấu nháy trước. */
export function csvCell(v: string | number | null): string {
  let s = v === null ? '' : String(v)
  if (/^[=+\-@\t\r]/.test(s)) s = `'${s}`
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s
}

export function attendanceCsv(rep: AttReport, hm: (iso: string | null) => string): string {
  const day = [
    ['Ma', 'Ho ten', 'Vao', 'Ra', 'Noi diem danh', 'Cach (m)', 'Trang thai'],
    ...rep.rows.map((r) => [r.code, r.name, hm(r.vao), hm(r.ra), r.place, r.distanceM, statusText(r)]),
  ]
  const month = [
    [],
    ['Thang chua ngay', rep.day],
    ['Ma', 'Ho ten', 'Ngay cong', 'Lan tre', 'Phut tre'],
    ...rep.month.map((m) => [m.code, m.name, m.days, m.lateDays, m.lateMin]),
  ]
  return `﻿${[...day, ...month].map((l) => l.map(csvCell).join(',')).join('\r\n')}`
}

/** Số điện thoại chuẩn hoá giống DB (AGENTS 29): bỏ ký tự không phải số, 84… → 0…. */
export const staffPhoneOk = (raw: string): boolean => {
  const d = raw.replace(/\D/g, '')
  const n = d.startsWith('84') && d.length >= 11 ? `0${d.slice(2)}` : d
  return /^0\d{9,10}$/.test(n)
}

/** Giá phải là bội số của 1.000đ. */
export const priceOk = (n: number): boolean => Number.isInteger(n) && n >= 0 && n % 1000 === 0
