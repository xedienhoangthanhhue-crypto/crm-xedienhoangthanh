import {
  BarChart3,
  Bus,
  Calculator,
  Car,
  Clock,
  Crown,
  Flag,
  Handshake,
  LifeBuoy,
  Settings,
  ShieldCheck,
  Ticket,
  Users,
  Wallet,
  Wrench,
} from 'lucide-react'
import type { IconName } from '../types'

const ICONS: Record<IconName, typeof Bus> = {
  ticket: Ticket,
  bus: Bus,
  car: Car,
  wallet: Wallet,
  users: Users,
  settings: Settings,
  chart: BarChart3,
  handshake: Handshake,
  shield: ShieldCheck,
  clock: Clock,
  calculator: Calculator,
  wrench: Wrench,
  steering: LifeBuoy,
  crown: Crown,
  flag: Flag,
}

export function GuideIcon({ name, className = 'w-4 h-4' }: { name: IconName; className?: string }) {
  const Icon = ICONS[name]
  return <Icon className={className} aria-hidden="true" />
}

/** Nút chọn mục (SOP, vai trò, phân hệ). */
export const pick = (on: boolean) =>
  `rounded-lg border px-3 py-2 text-left text-xs font-semibold transition ${
    on
      ? 'border-imperial-600 bg-imperial-600 text-white'
      : 'border-slate-200 bg-white text-slate-700 hover:border-imperial-500'
  }`

export const card = 'rounded-xl border border-slate-200 bg-white p-4 print:break-inside-avoid'
