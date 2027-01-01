import type { PermissionKey } from '@/shared/auth/permission-keys'

export type ViewKey =
  | 'quick'
  | 'overtime'
  | 'waitlist'
  | 'drivers'
  | 'dashboard'
  | 'ticketing'
  | 'dispatch'
  | 'requests'
  | 'ask'
  | 'fleet'
  | 'shift'
  | 'team'
  | 'finance'
  | 'einvoice'
  | 'marketing'
  | 'ctv-khach'
  | 'hr'
  | 'settings'

export type IconName =
  | 'zap'
  | 'layout-dashboard'
  | 'ticket'
  | 'bus'
  | 'battery-charging'
  | 'wallet'
  | 'hand-coins'
  | 'users'
  | 'user-plus'
  | 'settings'

export type NavGroup = 'top' | 'van-hanh' | 'tien-ctv' | 'he-thong'

export type NavItem = {
  key: ViewKey
  href: string
  label: string
  icon?: IconName
  emoji?: string
  group: NavGroup
  /** Có MỘT trong các quyền này thì thấy mục (ẩn nút không phải bảo mật — trang và RPC vẫn kiểm lại, AGENTS 6). */
  anyOf: readonly PermissionKey[]
  /** Có quyền này thì thôi, vì đã có màn khác đủ hơn (vd người duyệt không cần màn xin duyệt). */
  notIf?: PermissionKey
}

/** Thứ tự và câu chữ theo sidebar legacy (03_GIAO_DIEN §2). "Khách CTV" là mục mới, cạnh CTV & Hoa hồng. */
export const NAV_ITEMS: readonly NavItem[] = [
  {
    key: 'quick',
    href: '/ban-nhanh',
    label: 'BÁN NHANH (Quầy)',
    icon: 'zap',
    group: 'top',
    anyOf: ['ticket.sell'],
  },
  {
    key: 'overtime',
    href: '/bu-gio',
    label: 'Bù giờ',
    emoji: '⏱️',
    group: 'top',
    anyOf: ['finance.mark_paid'],
  },
  {
    key: 'waitlist',
    href: '/hang-cho',
    label: 'Hàng chờ đăng ký',
    emoji: '⏳',
    group: 'top',
    anyOf: ['waitlist.manage', 'waitlist.view'],
  },
  {
    key: 'drivers',
    href: '/lai-xe',
    label: 'Lái xe & Hàng lượt',
    emoji: '🚦',
    group: 'top',
    anyOf: ['queue.self', 'queue.reorder', 'queue.view'],
  },
  {
    key: 'dashboard',
    href: '/tong-quan',
    label: '1. Tổng quan',
    icon: 'layout-dashboard',
    group: 'van-hanh',
    anyOf: ['report.view', 'ticket.view'],
  },
  {
    key: 'ticketing',
    href: '/ban-ve',
    label: '2. Bán vé',
    icon: 'ticket',
    group: 'van-hanh',
    anyOf: ['ticket.view'],
  },
  {
    key: 'dispatch',
    href: '/dieu-xe',
    label: '3. Điều xe',
    icon: 'bus',
    group: 'van-hanh',
    anyOf: ['dispatch.assign', 'dispatch.view'],
  },
  {
    key: 'requests',
    href: '/yeu-cau-nhan-vien',
    label: 'Yêu cầu nhân viên',
    emoji: '🙋',
    group: 'van-hanh',
    anyOf: ['dispatch.overtime_waive'],
  },
  {
    key: 'ask',
    href: '/xin-duyet',
    label: 'Yêu cầu điều hành duyệt',
    emoji: '📨',
    group: 'van-hanh',
    anyOf: ['dispatch.overtime_request'],
    notIf: 'dispatch.overtime_waive',
  },
  {
    key: 'fleet',
    href: '/doi-xe',
    label: '4. Đội xe',
    icon: 'battery-charging',
    group: 'van-hanh',
    anyOf: ['fleet.view'],
  },
  {
    key: 'shift',
    href: '/ca-lam-viec',
    label: 'Ca làm hôm nay',
    emoji: '👥',
    group: 'van-hanh',
    anyOf: ['shift.view'],
  },
  {
    key: 'team',
    href: '/to-cua-toi',
    label: 'Tổ của tôi',
    emoji: '🧑‍🤝‍🧑',
    group: 'top',
    anyOf: ['team.view'],
  },
  {
    key: 'finance',
    href: '/doi-soat',
    label: '5. Đối soát tiền',
    icon: 'wallet',
    group: 'tien-ctv',
    anyOf: ['finance.mark_paid', 'finance.reconcile'],
  },
  {
    key: 'einvoice',
    href: '/hoa-don-dien-tu',
    label: 'Hóa đơn điện tử',
    emoji: '🧾',
    group: 'tien-ctv',
    anyOf: ['finance.einvoice_view'],
  },
  {
    key: 'marketing',
    href: '/ctv',
    label: '6. CTV & Hoa hồng',
    icon: 'hand-coins',
    group: 'tien-ctv',
    anyOf: ['commission.view_all', 'commission.view_own', 'lead.report'],
  },
  {
    key: 'ctv-khach',
    href: '/khach-ctv',
    label: 'Khách CTV',
    icon: 'user-plus',
    group: 'tien-ctv',
    anyOf: ['lead.create', 'lead.lookup'],
  },
  {
    key: 'hr',
    href: '/nhan-su',
    label: '7. Nhân sự & Bảng giá',
    icon: 'users',
    group: 'he-thong',
    anyOf: ['hr.view', 'pricing.edit'],
  },
  {
    key: 'settings',
    href: '/cai-dat',
    label: 'Cài đặt',
    icon: 'settings',
    group: 'he-thong',
    anyOf: [
      'settings.roles',
      'settings.bank_accounts',
      'settings.general',
      'audit.view',
      'quality.create',
      'quality.manage',
    ],
  },
]

export const GROUP_LABEL: Record<Exclude<NavGroup, 'top'>, string> = {
  'van-hanh': 'Vận hành',
  'tien-ctv': 'Tiền & Cộng tác viên',
  'he-thong': 'Hệ thống',
}

/** NGUYÊN VĂN `VIEW_META` của legacy (03_GIAO_DIEN §3). */
export const VIEW_META: Record<ViewKey, { badge: string; title: string; subtitle: string }> = {
  quick: {
    badge: 'Quầy vé',
    title: 'Bán nhanh',
    subtitle: 'Chọn số khách → gói → thanh toán → BÁN. Lái xe quét QR trên vé để nhận chuyến',
  },
  overtime: {
    badge: 'Quầy vé',
    title: 'Bù giờ',
    subtitle: 'Xe trễ giờ cần thu tiền, vé bù giờ đã thu hôm nay và in lại',
  },
  shift: {
    badge: 'Quản lý xe',
    title: 'Ca làm hôm nay',
    subtitle: 'Ai đi làm, giờ vào ra, ai chạy xe nào, bao nhiêu người trong ca',
  },
  team: {
    badge: 'Tổ trưởng',
    title: 'Tổ của tôi',
    subtitle: 'Giờ vào ca, giờ ra ca và trạng thái của từng người trong tổ',
  },
  einvoice: {
    badge: 'Kế toán',
    title: 'Hóa đơn điện tử',
    subtitle: 'Xuất hóa đơn Viettel SInvoice cho đoàn đã hoàn tất, đã thu tiền',
  },
  waitlist: {
    badge: 'Quầy vé',
    title: 'Hàng chờ đăng ký',
    subtitle: 'Khách đăng ký khi hết xe → xe về thì gọi khách mua vé theo thứ tự',
  },
  drivers: {
    badge: 'Lái xe',
    title: 'Lái xe & Hàng lượt',
    subtitle: 'Vào ca → nhận xe → quét QR trên vé → chở khách → chụp ảnh trả khách',
  },
  dashboard: {
    badge: 'Mục 1/7',
    title: 'Tổng quan vận hành',
    subtitle: 'Doanh thu, số khách, hàng chờ, xe đang chạy và cảnh báo tự động',
  },
  ticketing: {
    badge: 'Mục 2/7',
    title: 'Bán vé',
    subtitle: 'Tạo đơn, tra cứu 3 số cuối SĐT, nguồn khách và CTV giới thiệu',
  },
  dispatch: {
    badge: 'Mục 3/7',
    title: 'Điều xe',
    subtitle: 'Hàng chờ, gợi ý xe chạy ít chuyến, đồng hồ đếm ngược và cảnh báo quá giờ',
  },
  requests: {
    badge: 'Quản lý xe',
    title: 'Yêu cầu nhân viên',
    subtitle: 'Quầy xin hủy tiền bù giờ khi bất khả kháng: đồng ý hoặc không, có ghi lại',
  },
  ask: {
    badge: 'Quầy vé',
    title: 'Yêu cầu điều hành duyệt',
    subtitle: 'Xin hủy tiền bù giờ khi bất khả kháng: chưa gửi, đã gửi chờ duyệt, đã trả lời',
  },
  fleet: {
    badge: 'Mục 4/7',
    title: 'Đội xe',
    subtitle: 'Thêm/sửa xe, biển số, tài xế phụ trách, trạng thái sạc và bảo trì',
  },
  finance: {
    badge: 'Mục 5/7',
    title: 'Đối soát tiền',
    subtitle: 'Giao dịch tiền mặt / chuyển khoản, chi phí và đối soát cuối ca',
  },
  marketing: {
    badge: 'Mục 6/7',
    title: 'CTV & Hoa hồng',
    subtitle: 'Hoa hồng tự động theo số xe cho 5 cộng tác viên, xuất Excel',
  },
  'ctv-khach': {
    badge: 'CTV',
    title: 'Khách CTV giữ chỗ',
    subtitle: 'Ghi SĐT khách đã tư vấn ngoài cổng → quầy gõ 3 số cuối là bán được',
  },
  hr: {
    badge: 'Mục 7/7',
    title: 'Nhân sự & Bảng giá',
    subtitle: 'Danh sách nhân sự và bảng giá tuyến (sửa giá trực tiếp)',
  },
  settings: {
    badge: 'Hệ thống',
    title: 'Cài đặt',
    subtitle: 'Phân quyền, tài khoản ngân hàng, cấu hình chung, nhật ký và chất lượng dịch vụ',
  },
}

/** Tên vai trò hiển thị ở khối "Vai trò" của sidebar. */
export const ROLE_LABEL: Record<string, string> = {
  giam_doc: 'Ban Giám đốc',
  ke_toan: 'Kế toán',
  dieu_hanh: 'Điều hành',
  ban_ve: 'Nhân viên Bán vé',
  lai_xe: 'Lái xe',
  kinh_doanh: 'Kinh doanh',
  ctv: 'Cộng tác viên',
  ky_thuat: 'Kỹ thuật',
}

/** Lái xe và CTV dùng màn riêng, KHÔNG có sidebar (03_GIAO_DIEN §2). */
export function hasSidebar(role: string): boolean {
  return role !== 'lai_xe' && role !== 'ctv'
}

export function visibleNav(permissions: readonly string[]): NavItem[] {
  const has = new Set(permissions)
  return NAV_ITEMS.filter(
    (item) => item.anyOf.some((p) => has.has(p)) && !(item.notIf && has.has(item.notIf)),
  )
}

export function findNav(key: ViewKey): NavItem {
  const item = NAV_ITEMS.find((i) => i.key === key)
  if (!item) throw new Error(`Không có màn ${key}`)
  return item
}

export function viewKeyFromPath(pathname: string): ViewKey | null {
  const seg = `/${pathname.split('/').filter(Boolean)[0] ?? ''}`
  return NAV_ITEMS.find((i) => i.href === seg)?.key ?? null
}

/** Màn đầu tiên người dùng được vào. Lái xe → lái xe; CTV → khách CTV; còn lại theo thứ tự sidebar. */
export function homeHref(role: string, permissions: readonly string[]): string | null {
  const nav = visibleNav(permissions)
  const prefer: ViewKey | null = role === 'lai_xe' ? 'drivers' : role === 'ctv' ? 'ctv-khach' : null
  const first =
    (prefer && nav.find((i) => i.key === prefer)) || nav.find((i) => i.key === 'dashboard') || nav[0]
  return first?.href ?? null
}

export function canView(key: ViewKey, permissions: readonly string[]): boolean {
  return visibleNav(permissions).some((i) => i.key === key)
}
