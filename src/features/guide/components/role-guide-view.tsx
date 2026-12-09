'use client'

import { CheckCircle2, Circle } from 'lucide-react'
import Link from 'next/link'
import { splitRoute } from '../domain/search'
import type { RoleGuide } from '../types'
import { card, GuideIcon, pick } from './icons'

export function RoleGuideView({
  roles,
  selectedKey,
  onSelect,
  done,
  onToggle,
}: {
  roles: RoleGuide[]
  selectedKey: string
  onSelect: (key: string) => void
  done: ReadonlySet<string>
  onToggle: (id: string) => void
}) {
  const role = roles.find((r) => r.key === selectedKey) ?? roles[0]
  if (!role) return null

  return (
    <div className="space-y-4">
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-3 lg:grid-cols-5 print:hidden">
        {roles.map((r) => (
          <button
            key={r.key}
            type="button"
            aria-pressed={r.key === role.key}
            onClick={() => onSelect(r.key)}
            className={`${pick(r.key === role.key)} flex items-center gap-2`}
          >
            <GuideIcon name={r.iconName} />
            {r.title}
          </button>
        ))}
      </div>

      <div className={card}>
        <div className="flex flex-wrap items-center gap-2">
          <h3 className="text-base font-bold text-slate-900">{role.title}</h3>
          <span className={`rounded px-2 py-0.5 text-[11px] font-bold ${role.badgeColor}`}>{role.badge}</span>
        </div>
        <p className="text-sm text-slate-600">{role.description}</p>
      </div>

      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <section className={card}>
          <h4 className="mb-2 font-bold text-slate-900">Lịch trình tác nghiệp trong ngày</h4>
          <ul className="space-y-1.5">
            {role.dailyChecklist.map((line) => {
              const id = `${role.key}:${line}`
              const on = done.has(id)
              const { text, path } = splitRoute(line)
              return (
                <li
                  key={line}
                  className={`flex items-center gap-2 rounded-lg border px-2.5 py-2 ${on ? 'border-emerald-300 bg-emerald-50' : 'border-slate-200'}`}
                >
                  <button
                    type="button"
                    aria-pressed={on}
                    onClick={() => onToggle(id)}
                    className="flex flex-1 items-start gap-2 text-left text-sm"
                  >
                    {on ? (
                      <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-emerald-600" aria-hidden="true" />
                    ) : (
                      <Circle className="mt-0.5 h-4 w-4 shrink-0 text-slate-400" aria-hidden="true" />
                    )}
                    <span className={on ? 'text-emerald-800 line-through' : 'text-slate-800'}>{text}</span>
                  </button>
                  {path && (
                    <Link href={path} className="shrink-0 font-mono text-[11px] text-imperial-600 underline">
                      {path}
                    </Link>
                  )}
                </li>
              )
            })}
          </ul>
        </section>
        <section className={card}>
          <h4 className="mb-2 font-bold text-slate-900">Nhiệm vụ &amp; Trách nhiệm chủ chốt</h4>
          <ul className="list-disc space-y-1.5 pl-5 text-sm text-slate-700">
            {role.keyResponsibilities.map((x) => (
              <li key={x}>{x}</li>
            ))}
          </ul>
        </section>
      </div>

      <section>
        <h4 className="mb-2 font-bold text-slate-900">Các màn hình nghiệp vụ được phân quyền truy cập</h4>
        <div className="grid grid-cols-1 gap-2 sm:grid-cols-2 lg:grid-cols-3">
          {role.allowedRoutes.map((r) => (
            <Link key={r.path} href={r.path} className={`${card} hover:border-imperial-500`}>
              <span className="block text-sm font-bold text-slate-900">{r.label}</span>
              <span className="block text-xs text-slate-600">{r.desc}</span>
              <code className="text-[11px] text-imperial-600">{r.path}</code>
            </Link>
          ))}
        </div>
      </section>

      <div className="rounded-xl border border-red-300 bg-red-50 p-4 text-red-800">
        <h4 className="font-bold">Hành vi bị nghiêm cấm đối với vai trò này</h4>
        <ul className="list-disc pl-5 text-sm">
          {role.prohibitedActions.map((x) => (
            <li key={x}>{x}</li>
          ))}
        </ul>
      </div>
      <div className="rounded-xl border border-amber-300 bg-amber-50 p-4 text-amber-900">
        <h4 className="font-bold">Nguyên tắc bảo vệ dữ liệu &amp; Tuân thủ</h4>
        <p className="text-sm">{role.securityNote}</p>
      </div>
    </div>
  )
}
