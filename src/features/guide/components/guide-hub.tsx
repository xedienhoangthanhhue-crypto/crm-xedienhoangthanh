'use client'

import { Printer, Search } from 'lucide-react'
import { useState } from 'react'
import { type Hit, searchGuide } from '../domain/search'
import type { GuideData } from '../types'
import { card } from './icons'
import { ModuleGuideView } from './module-guide-view'
import { RoleGuideView } from './role-guide-view'
import { RulesView } from './rules-view'
import { WorkflowVisualizer } from './workflow-visualizer'

const TABS = [
  { key: 'workflow', label: 'Quy trình (SOP)' },
  { key: 'role', label: 'Theo vai trò nhân sự' },
  { key: 'module', label: 'Theo phân hệ' },
  { key: 'rule', label: 'Quy tắc nghiệp vụ' },
] as const
type Tab = (typeof TABS)[number]['key']

const GROUPS: { kind: Hit['kind']; label: string }[] = [
  { kind: 'workflow', label: 'Quy trình' },
  { kind: 'module', label: 'Phân hệ' },
  { kind: 'rule', label: 'Quy tắc' },
  { kind: 'role', label: 'Vai trò' },
]

export function GuideHub({ data, myRole }: { data: GuideData; myRole: string }) {
  const [tab, setTab] = useState<Tab>('workflow')
  const [query, setQuery] = useState('')
  const [workflowId, setWorkflowId] = useState(data.workflows[0]?.id ?? '')
  const [roleKey, setRoleKey] = useState(
    data.roles.some((r) => r.key === myRole) ? myRole : (data.roles[0]?.key ?? ''),
  )
  const [moduleId, setModuleId] = useState(data.modules[0]?.id ?? '')
  const [done, setDone] = useState<ReadonlySet<string>>(new Set())

  const searching = query.trim() !== ''
  const hits = searchGuide(data, query)
  const stats = [
    [data.workflows.length, 'quy trình tiêu chuẩn (SOP)'],
    [data.roles.length, 'vai trò nhân sự'],
    [data.modules.length, 'phân hệ nghiệp vụ'],
    [data.rules.reduce((n, g) => n + g.rules.length, 0), 'quy tắc cần nhớ'],
  ] as const

  const openHit = (h: Hit) => {
    if (h.kind === 'workflow') setWorkflowId(h.id)
    if (h.kind === 'role') setRoleKey(h.id)
    if (h.kind === 'module') setModuleId(h.id)
    setTab(h.kind)
    setQuery('')
  }
  const toggle = (id: string) =>
    setDone((prev) => {
      const next = new Set(prev)
      if (!next.delete(id)) next.add(id)
      return next
    })

  return (
    <div className="space-y-4">
      <section className="royal-gradient rounded-2xl p-5 text-white print:bg-none print:p-0 print:text-slate-900">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="max-w-2xl space-y-2">
            <span className="gold-gradient inline-block rounded px-2 py-0.5 text-[11px] font-bold uppercase text-slate-900">
              Cẩm nang vận hành &amp; bản vẽ quy trình (SOP)
            </span>
            <h1 className="font-serif text-2xl font-bold text-royalGold-400 print:text-slate-900">
              Làm đúng ngay từ lần đầu
            </h1>
            <p className="text-sm text-purple-100 print:text-slate-700">
              Tên nút, trạng thái, con số và quyền hạn trong tài liệu được đối chiếu với phần mềm đang chạy.
            </p>
          </div>
          <button
            type="button"
            onClick={() => window.print()}
            className="flex items-center gap-1.5 rounded-lg border border-white/30 px-3 py-2 text-xs font-semibold hover:bg-white/10 print:hidden"
          >
            <Printer className="h-4 w-4" aria-hidden="true" />
            In tài liệu
          </button>
        </div>
        <div className="mt-4 grid grid-cols-2 gap-2 sm:grid-cols-4 print:hidden">
          {stats.map(([n, label]) => (
            <div key={label} className="rounded-lg bg-white/10 px-3 py-2">
              <span className="block text-xl font-bold text-royalGold-400">{n}</span>
              <span className="text-xs text-purple-100">{label}</span>
            </div>
          ))}
        </div>
      </section>

      <div className="flex gap-2 print:hidden">
        <div className="relative flex-1">
          <Search className="absolute left-3 top-3 h-4 w-4 text-slate-400" aria-hidden="true" />
          <input
            type="search"
            aria-label="Tìm trong cẩm nang"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder="Tìm: hủy đơn, bù giờ, chốt ca, quét vé…"
            className="w-full rounded-lg border border-slate-300 bg-white py-2.5 pl-9 pr-3 text-sm focus:border-imperial-600 focus:outline-none"
          />
        </div>
        {searching && (
          <button
            type="button"
            onClick={() => setQuery('')}
            className="rounded-lg border border-slate-300 bg-white px-3 text-xs font-semibold hover:bg-slate-100"
          >
            Xóa tìm kiếm
          </button>
        )}
      </div>

      {searching ? (
        <div className="space-y-4">
          {hits.length === 0 && (
            <p className={`${card} text-sm text-slate-600`}>
              Không tìm thấy “{query.trim()}”. Thử: hủy đơn, bù giờ, chốt ca, quét vé, hoa hồng, mật khẩu.
            </p>
          )}
          {GROUPS.map(({ kind, label }) => {
            const list = hits.filter((h) => h.kind === kind)
            if (list.length === 0) return null
            return (
              <section key={kind}>
                <h3 className="mb-2 text-sm font-bold text-slate-900">
                  {label} ({list.length})
                </h3>
                <div className="grid grid-cols-1 gap-2 md:grid-cols-2">
                  {list.map((h) => (
                    <button
                      key={`${h.id}-${h.title}`}
                      type="button"
                      onClick={() => openHit(h)}
                      className={`${card} text-left hover:border-imperial-500`}
                    >
                      <span className="block text-sm font-bold text-slate-900">{h.title}</span>
                      <span className="block text-xs text-slate-600">{h.snippet}</span>
                    </button>
                  ))}
                </div>
              </section>
            )
          })}
        </div>
      ) : (
        <>
          <div role="tablist" className="flex gap-1 overflow-x-auto border-b border-slate-200 print:hidden">
            {TABS.map((t) => (
              <button
                key={t.key}
                type="button"
                role="tab"
                aria-selected={tab === t.key}
                onClick={() => setTab(t.key)}
                className={`whitespace-nowrap border-b-2 px-3 py-2 text-sm font-semibold ${
                  tab === t.key
                    ? 'border-imperial-600 text-imperial-700'
                    : 'border-transparent text-slate-500'
                }`}
              >
                {t.label}
              </button>
            ))}
          </div>
          <div role="tabpanel">
            {tab === 'workflow' && (
              <WorkflowVisualizer
                workflows={data.workflows}
                selectedId={workflowId}
                onSelect={setWorkflowId}
              />
            )}
            {tab === 'role' && (
              <RoleGuideView
                roles={data.roles}
                selectedKey={roleKey}
                onSelect={setRoleKey}
                done={done}
                onToggle={toggle}
              />
            )}
            {tab === 'module' && (
              <ModuleGuideView modules={data.modules} selectedId={moduleId} onSelect={setModuleId} />
            )}
            {tab === 'rule' && <RulesView groups={data.rules} />}
          </div>
        </>
      )}
    </div>
  )
}
