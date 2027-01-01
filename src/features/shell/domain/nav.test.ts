import { describe, expect, it } from 'vitest'
import { canView, hasSidebar, homeHref, NAV_ITEMS, VIEW_META, viewKeyFromPath, visibleNav } from './nav'

// Quyền mặc định theo 02_DATABASE_PHAN_QUYEN §5 (giống supabase/tests/database/02_phan_quyen.test.sql)
const BAN_VE = [
  'ticket.sell',
  'ticket.view',
  'ticket.invoice',
  'dispatch.assign',
  'dispatch.complete',
  'finance.mark_paid',
  'queue.reorder',
  'queue.pass_other',
  'lead.lookup',
  'fleet.view',
  'fleet.gps',
  'waitlist.manage',
  'dispatch.overtime_request',
]
const LAI_XE = ['queue.self']
const CTV = ['lead.create', 'commission.view_own']
const KE_TOAN = [
  'ticket.view',
  'finance.mark_paid',
  'finance.reconcile',
  'finance.reconcile_own',
  'finance.edit_money',
  'report.view',
  'commission.view_all',
  'audit.view',
]

const keys = (perms: string[]) => visibleNav(perms).map((i) => i.key)

describe('sidebar theo quyền', () => {
  it('quầy bán vé thấy Bán nhanh, Lái xe (sắp hàng), Bán vé, Điều xe, Đội xe, Đối soát, Khách CTV; không thấy Nhân sự', () => {
    expect(keys(BAN_VE)).toEqual([
      'quick',
      'overtime',
      'waitlist',
      'drivers',
      'dashboard',
      'ticketing',
      'dispatch',
      'ask',
      'fleet',
      'finance',
      'ctv-khach',
    ])
  })
  it('lái xe chỉ thấy màn Lái xe', () => {
    expect(keys(LAI_XE)).toEqual(['drivers'])
  })
  it('CTV thấy CTV & Hoa hồng và Khách CTV', () => {
    expect(keys(CTV)).toEqual(['marketing', 'ctv-khach'])
  })
  it('kế toán không thấy Bán nhanh', () => {
    expect(keys(KE_TOAN)).not.toContain('quick')
    expect(keys(KE_TOAN)).toContain('finance')
  })
  it('tổ trưởng (lái xe + team.view) thấy Tổ của tôi, lái xe thường thì không', () => {
    expect(keys([...LAI_XE, 'team.view'])).toContain('team')
    expect(keys(LAI_XE)).not.toContain('team')
  })
  it('người duyệt thấy Yêu cầu nhân viên; quầy chỉ xin nên thấy màn xin duyệt', () => {
    expect(keys(['dispatch.overtime_waive'])).toEqual(['requests'])
    expect(keys(BAN_VE)).not.toContain('requests')
    // Giám đốc có cả hai quyền: chỉ hiện màn duyệt cho gọn
    expect(keys(['dispatch.overtime_waive', 'dispatch.overtime_request'])).toEqual(['requests'])
  })
  it('không có quyền nào → không có mục nào', () => {
    expect(visibleNav([])).toEqual([])
  })
  it('thứ tự các mục giữ như sidebar legacy', () => {
    expect(NAV_ITEMS.map((i) => i.key)).toEqual([
      'quick',
      'overtime',
      'waitlist',
      'drivers',
      'dashboard',
      'ticketing',
      'dispatch',
      'requests',
      'ask',
      'fleet',
      'shift',
      'team',
      'finance',
      'einvoice',
      'marketing',
      'ctv-khach',
      'hr',
      'settings',
    ])
  })
})

describe('khung trang', () => {
  it('lái xe và CTV không có sidebar, vai trò khác có', () => {
    expect(hasSidebar('lai_xe')).toBe(false)
    expect(hasSidebar('ctv')).toBe(false)
    expect(hasSidebar('ban_ve')).toBe(true)
    expect(hasSidebar('giam_doc')).toBe(true)
  })
  it('màn đầu tiên theo vai trò', () => {
    expect(homeHref('lai_xe', LAI_XE)).toBe('/lai-xe')
    expect(homeHref('ctv', CTV)).toBe('/khach-ctv')
    expect(homeHref('ban_ve', BAN_VE)).toBe('/tong-quan')
    expect(homeHref('ban_ve', [])).toBeNull()
  })
  it('canView và viewKeyFromPath', () => {
    expect(canView('hr', BAN_VE)).toBe(false)
    expect(canView('quick', BAN_VE)).toBe(true)
    expect(viewKeyFromPath('/doi-xe')).toBe('fleet')
    expect(viewKeyFromPath('/doi-xe/chi-tiet')).toBe('fleet')
    expect(viewKeyFromPath('/khong-co')).toBeNull()
  })
  it('tiêu đề màn theo quy trình quét QR nhận chuyến (0048)', () => {
    expect(VIEW_META.quick.subtitle).toBe(
      'Chọn số khách → gói → thanh toán → BÁN. Lái xe quét QR trên vé để nhận chuyến',
    )
    expect(VIEW_META.drivers.subtitle).not.toContain('điểm danh lượt')
    expect(VIEW_META['ctv-khach'].title).toBe('Khách CTV giữ chỗ')
  })
})
