'use client'

import {
  BatteryCharging,
  BookOpen,
  Bus,
  HandCoins,
  LayoutDashboard,
  Menu,
  Settings,
  Ticket,
  UserCheck,
  UserPlus,
  Users,
  Wallet,
  X,
  Zap,
} from 'lucide-react'
import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { useState } from 'react'
import { vi } from '@/shared/i18n/vi'
import {
  GROUP_LABEL,
  type IconName,
  type NavGroup,
  type NavItem,
  VIEW_META,
  viewKeyFromPath,
} from '../domain/nav'

const ICONS: Record<IconName, typeof Zap> = {
  zap: Zap,
  'layout-dashboard': LayoutDashboard,
  ticket: Ticket,
  bus: Bus,
  'battery-charging': BatteryCharging,
  wallet: Wallet,
  'hand-coins': HandCoins,
  users: Users,
  'user-plus': UserPlus,
  settings: Settings,
}

type Props = {
  nav: NavItem[]
  roleLabel: string
  userName: string
  withSidebar: boolean
  logout: () => Promise<void>
  /** Tổ trưởng: nền và đầu trang khác màu để phân biệt với lái xe thường. */
  leader?: boolean
  /** Chỗ đặt nút phụ trên header (vd: Điểm danh). */
  headerSlot?: React.ReactNode
  children: React.ReactNode
}

const base = 'nav-item w-full flex items-center justify-between px-3 rounded-lg transition'

function NavLink({ item, active, onNavigate }: { item: NavItem; active: boolean; onNavigate: () => void }) {
  const Icon = item.icon ? ICONS[item.icon] : null
  const label = (
    <span className="flex items-center gap-2.5">
      {Icon && <Icon className="w-4 h-4" aria-hidden="true" />}
      {item.emoji && <span aria-hidden="true">{item.emoji}</span>}
      {item.label}
    </span>
  )
  const style =
    item.key === 'quick'
      ? `${base} py-3 mb-2 text-sm font-bold text-slate-900 gold-gradient hover:opacity-90`
      : item.key === 'drivers'
        ? `${base} py-2.5 mb-2 text-xs font-bold text-white bg-emerald-600/80 hover:bg-emerald-600`
        : `${base} py-2.5 text-xs text-purple-100 hover:bg-white/10`
  return (
    <Link
      href={item.href}
      onClick={onNavigate}
      aria-current={active ? 'page' : undefined}
      className={`${style} ${active && item.key !== 'quick' && item.key !== 'drivers' ? 'active' : ''}`}
    >
      {label}
    </Link>
  )
}

export function AppShell({
  nav,
  roleLabel,
  userName,
  withSidebar,
  logout,
  headerSlot,
  leader,
  children,
}: Props) {
  const pathname = usePathname()
  const [menuOpen, setMenuOpen] = useState(false)
  const [userOpen, setUserOpen] = useState(false)
  const activeKey = viewKeyFromPath(pathname)
  const meta = activeKey ? VIEW_META[activeKey] : null
  const close = () => setMenuOpen(false)
  const onGuide = pathname === '/guide'
  const teamLink = nav.find((i) => i.key === 'team')

  const groups: { key: NavGroup; items: NavItem[] }[] = (['top', 'van-hanh', 'tien-ctv', 'he-thong'] as const)
    .map((key) => ({ key, items: nav.filter((i) => i.group === key) }))
    .filter((g) => g.items.length > 0)

  return (
    <div
      className={`min-h-screen flex flex-col lg:flex-row overflow-x-hidden print:block print:overflow-visible ${leader ? 'bg-amber-100' : ''}`}
    >
      {withSidebar && menuOpen && (
        <button
          type="button"
          aria-label={vi.shell.closeMenu}
          onClick={close}
          className="fixed inset-0 bg-slate-900/60 backdrop-blur-xs z-40 lg:hidden"
        />
      )}

      {withSidebar && (
        <aside
          className={`fixed lg:static inset-y-0 left-0 z-50 w-72 royal-gradient text-white flex flex-col shrink-0 transform transition-transform duration-200 border-r border-amber-500/20 ${menuOpen ? 'translate-x-0' : '-translate-x-full'} lg:translate-x-0 print:hidden`}
        >
          <div className="p-4 border-b border-white/10 flex items-center justify-between">
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 rounded-full gold-gradient flex items-center justify-center text-imperial-900 font-serif font-bold text-lg shadow-md">
                HT
              </div>
              <div>
                <h1 className="font-serif font-bold text-base text-royalGold-400 leading-tight">
                  {vi.appName}
                </h1>
                <p className="text-[11px] text-purple-200/80">{vi.shell.brandSub}</p>
              </div>
            </div>
            <button
              type="button"
              onClick={close}
              aria-label={vi.shell.closeMenu}
              className="lg:hidden p-1.5 rounded-lg text-purple-200 hover:bg-white/10"
            >
              <X className="w-5 h-5" />
            </button>
          </div>

          <div className="px-4 py-2.5 bg-white/5 border-b border-white/10 flex items-center text-xs">
            <div className="flex items-center gap-2">
              <span className="w-2 h-2 rounded-full bg-emerald-400 animate-pulse" />
              <span className="text-purple-200">{vi.shell.roleLabel}</span>
              <strong className="text-royalGold-400">{roleLabel}</strong>
            </div>
          </div>

          <nav className="flex-1 overflow-y-auto custom-scrollbar py-3 px-2 space-y-1">
            {groups.map((g) => (
              <div key={g.key} className="space-y-1">
                {g.key !== 'top' && (
                  <div className="px-3 pt-3 pb-1 text-[10px] font-semibold uppercase tracking-wider text-purple-300/60">
                    {GROUP_LABEL[g.key]}
                  </div>
                )}
                {g.items.map((item) => (
                  <NavLink key={item.key} item={item} active={item.key === activeKey} onNavigate={close} />
                ))}
              </div>
            ))}
            {/* Mọi vai trò đều có, không phụ thuộc quyền */}
            <Link
              href="/guide"
              onClick={close}
              aria-current={onGuide ? 'page' : undefined}
              className={`${base} py-2.5 mt-3 text-xs text-purple-100 hover:bg-white/10 ${onGuide ? 'active' : ''}`}
            >
              <span className="flex items-center gap-2.5">
                <BookOpen className="w-4 h-4" aria-hidden="true" />
                Hướng dẫn &amp; SOP
              </span>
            </Link>
          </nav>

          <div className="p-3.5 border-t border-white/10 bg-black/20 text-[11px] text-purple-200/75 space-y-1">
            <div className="font-semibold text-royalGold-400">{vi.shell.companyName}</div>
            <div>{vi.shell.address}</div>
            <div>
              {vi.shell.hotlineLabel} <span className="text-white font-medium">{vi.shell.hotline}</span> ·{' '}
              {vi.shell.taxLabel} {vi.shell.taxId}
            </div>
          </div>
        </aside>
      )}

      <div className="flex-1 flex flex-col min-w-0">
        <header
          className={`${leader ? 'bg-amber-50 border-t-4 border-t-amber-500' : 'bg-white'} border-b border-slate-200 sticky top-0 z-30 px-4 lg:px-6 py-2 sm:py-3 flex items-center justify-between gap-2 sm:gap-3 sm:flex-wrap ${leader && !withSidebar ? 'flex-wrap' : ''} shadow-xs print:hidden`}
        >
          <div className="flex items-center gap-3 min-w-0">
            {withSidebar && (
              <button
                type="button"
                onClick={() => setMenuOpen(true)}
                aria-label={vi.shell.openMenu}
                className="lg:hidden grid place-items-center size-11 sm:size-auto sm:p-2 rounded-lg border border-slate-200 text-slate-700 hover:bg-slate-50"
              >
                <Menu className="w-5 h-5" />
              </button>
            )}
            <div className="min-w-0">
              {meta ? (
                <>
                  <div className="flex items-center gap-2 min-w-0">
                    <span className="hidden sm:inline-block shrink-0 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wider rounded bg-imperial-100 text-imperial-700">
                      {meta.badge}
                    </span>
                    <h2 className="truncate text-base sm:text-lg font-bold text-slate-900">{meta.title}</h2>
                  </div>
                  <p className="text-xs text-slate-500 hidden sm:block">{meta.subtitle}</p>
                </>
              ) : (
                <h2 className="text-base sm:text-lg font-bold text-slate-900">
                  {onGuide ? 'Hướng dẫn & SOP' : vi.appName}
                </h2>
              )}
            </div>
          </div>

          <div
            className={`flex items-center gap-2 sm:flex-wrap ${leader && !withSidebar ? 'flex-wrap w-full sm:w-auto' : 'shrink-0'}`}
          >
            {leader && (
              <span className="px-2.5 py-1 rounded-full bg-amber-500 text-white text-xs font-bold">
                ⭐ Tổ trưởng
              </span>
            )}
            {!withSidebar && pathname !== '/' && pathname !== '/lai-xe' && !onGuide && (
              <Link
                href="/"
                className="flex items-center gap-1.5 px-3 py-1 rounded-lg bg-slate-800 text-white text-xs font-bold hover:bg-slate-700"
              >
                <span aria-hidden="true">🏠</span>
                <span>Trang chủ</span>
              </Link>
            )}
            {!withSidebar && teamLink && (
              <Link
                href={teamLink.href}
                className="flex items-center gap-1.5 px-3 py-1 rounded-lg bg-amber-200 text-amber-900 text-xs font-bold hover:bg-amber-300"
              >
                <span aria-hidden="true">{teamLink.emoji}</span>
                <span>{teamLink.label}</span>
              </Link>
            )}
            {headerSlot}
            {/* Lái xe, CTV không có sidebar */}
            {!withSidebar && (
              <Link
                href={onGuide ? '/' : '/guide'}
                className="hidden sm:flex items-center gap-1.5 px-3 sm:py-1 rounded-lg bg-slate-100 text-slate-700 text-xs hover:bg-slate-200"
              >
                <BookOpen className="w-3.5 h-3.5 text-imperial-600" aria-hidden="true" />
                <span>{onGuide ? 'Về màn làm việc' : 'Hướng dẫn & SOP'}</span>
              </Link>
            )}
            <Link
              href="/xac-thuc"
              title="Xác thực 2 lớp"
              className="hidden sm:flex items-center gap-1.5 px-3 sm:py-1 rounded-lg bg-slate-100 text-slate-700 text-xs hover:bg-slate-200"
            >
              <UserCheck className="w-3.5 h-3.5 text-imperial-600" aria-hidden="true" />
              <span>{userName}</span>
            </Link>
            <form action={logout} className="hidden sm:block">
              <button
                type="submit"
                className="px-3 sm:py-1 rounded-lg text-xs font-semibold border border-slate-300 hover:bg-slate-100"
              >
                {vi.shell.logout}
              </button>
            </form>

            {/* Điện thoại: tên, hướng dẫn, đăng xuất gom vào một nút để thanh đầu trang chỉ một hàng */}
            <div className={`relative sm:hidden ${leader && !withSidebar ? 'ml-auto' : ''}`}>
              <button
                type="button"
                onClick={() => setUserOpen((v) => !v)}
                aria-label="Tài khoản"
                aria-expanded={userOpen}
                className="grid place-items-center size-11 rounded-lg bg-slate-100 text-slate-700"
              >
                <UserCheck className="w-5 h-5 text-imperial-600" aria-hidden="true" />
              </button>
              {userOpen && (
                <>
                  <button
                    type="button"
                    aria-label={vi.shell.closeMenu}
                    onClick={() => setUserOpen(false)}
                    className="fixed inset-0 z-40 cursor-default"
                  />
                  <div className="absolute right-0 top-12 z-50 w-56 rounded-xl border border-slate-200 bg-white shadow-lg p-1.5 text-sm">
                    <Link
                      href="/xac-thuc"
                      onClick={() => setUserOpen(false)}
                      className="flex items-center gap-2 min-h-11 px-3 rounded-lg hover:bg-slate-100"
                    >
                      <UserCheck className="w-4 h-4 text-imperial-600" aria-hidden="true" />
                      <span className="truncate">{userName}</span>
                    </Link>
                    {!withSidebar && (
                      <Link
                        href={onGuide ? '/' : '/guide'}
                        onClick={() => setUserOpen(false)}
                        className="flex items-center gap-2 min-h-11 px-3 rounded-lg hover:bg-slate-100"
                      >
                        <BookOpen className="w-4 h-4 text-imperial-600" aria-hidden="true" />
                        {onGuide ? 'Về màn làm việc' : 'Hướng dẫn & SOP'}
                      </Link>
                    )}
                    <form action={logout}>
                      <button
                        type="submit"
                        className="w-full text-left min-h-11 px-3 rounded-lg font-semibold hover:bg-slate-100"
                      >
                        {vi.shell.logout}
                      </button>
                    </form>
                  </div>
                </>
              )}
            </div>
          </div>
        </header>

        <main className="flex-1 p-4 lg:p-6 space-y-6 max-w-7xl w-full mx-auto print:p-0 print:max-w-none">
          {children}
        </main>
      </div>
    </div>
  )
}
