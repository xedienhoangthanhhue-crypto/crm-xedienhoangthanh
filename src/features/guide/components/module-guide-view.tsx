'use client'

import { ChevronDown, Lightbulb } from 'lucide-react'
import Link from 'next/link'
import { useState } from 'react'
import type { ModuleGuide } from '../types'
import { card, GuideIcon, pick } from './icons'
import { ShotList } from './shot-view'

export function ModuleGuideView({
  modules,
  selectedId,
  onSelect,
}: {
  modules: ModuleGuide[]
  selectedId: string
  onSelect: (id: string) => void
}) {
  const [open, setOpen] = useState<string | null>(null)
  const mod = modules.find((m) => m.id === selectedId) ?? modules[0]
  if (!mod) return null

  return (
    <div className="space-y-4">
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-3 lg:grid-cols-5 print:hidden">
        {modules.map((m) => (
          <button
            key={m.id}
            type="button"
            aria-pressed={m.id === mod.id}
            onClick={() => {
              onSelect(m.id)
              setOpen(null)
            }}
            className={`${pick(m.id === mod.id)} flex items-center gap-2`}
          >
            <GuideIcon name={m.iconName} />
            {m.title}
          </button>
        ))}
      </div>

      <div className={`${card} space-y-1`}>
        <div className="flex flex-wrap items-center gap-2">
          <h3 className="text-base font-bold text-slate-900">{mod.title}</h3>
          <Link
            href={mod.route}
            className="rounded bg-imperial-100 px-2 py-0.5 font-mono text-xs text-imperial-700"
          >
            {mod.route}
          </Link>
        </div>
        <p className="text-sm text-slate-600">{mod.summary}</p>
        <div className="flex flex-wrap gap-1.5">
          <span className="text-xs text-slate-500">Vai trò tham gia:</span>
          {mod.rolesInvolved.map((r) => (
            <span
              key={r}
              className="rounded bg-slate-100 px-2 py-0.5 text-[11px] font-semibold text-slate-700"
            >
              {r}
            </span>
          ))}
        </div>
      </div>

      <div className="grid grid-cols-1 gap-3 lg:grid-cols-2">
        {mod.features.map((f) => (
          <section key={f.name} className={`${card} space-y-2`}>
            <h4 className="font-bold text-slate-900">{f.name}</h4>
            <p className="text-sm text-slate-600">{f.description}</p>
            <p className="text-[11px] font-bold uppercase text-slate-500">Cách thực hiện</p>
            <ol className="space-y-1 text-sm text-slate-800">
              {f.howTo.map((h, i) => (
                <li key={h} className="flex gap-2">
                  <span
                    className={`flex h-5 w-5 shrink-0 items-center justify-center rounded-full text-[11px] font-bold ${f.shots ? 'bg-rose-600 text-white' : 'bg-slate-100 text-slate-600'}`}
                  >
                    {i + 1}
                  </span>
                  <span>{h}</span>
                </li>
              ))}
            </ol>
            {f.shots && <ShotList shots={f.shots} />}
            {f.tips && (
              <p className="flex gap-2 rounded-lg bg-amber-50 p-2.5 text-sm text-amber-900">
                <Lightbulb className="mt-0.5 h-4 w-4 shrink-0" aria-hidden="true" />
                {f.tips}
              </p>
            )}
          </section>
        ))}
      </div>

      <section className={card}>
        <h4 className="mb-2 font-bold text-slate-900">Câu hỏi thường gặp khi vận hành (FAQ)</h4>
        <div className="divide-y divide-slate-100">
          {mod.faq.map((f) => {
            const on = open === f.q
            return (
              <div key={f.q}>
                <button
                  type="button"
                  aria-expanded={on}
                  onClick={() => setOpen(on ? null : f.q)}
                  className="flex w-full items-center justify-between gap-2 py-2.5 text-left text-sm font-semibold"
                >
                  {f.q}
                  <ChevronDown className={`h-4 w-4 shrink-0 ${on ? 'rotate-180' : ''}`} aria-hidden="true" />
                </button>
                <p className={`pb-2.5 text-sm text-slate-600 ${on ? '' : 'hidden print:block'}`}>{f.a}</p>
              </div>
            )
          })}
        </div>
      </section>
    </div>
  )
}
