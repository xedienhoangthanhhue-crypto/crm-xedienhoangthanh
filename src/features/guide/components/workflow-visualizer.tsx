'use client'

import { AlertTriangle, Printer } from 'lucide-react'
import Link from 'next/link'
import { useState } from 'react'
import type { WorkflowDiagram, WorkflowNode } from '../types'
import { card, pick } from './icons'
import { ShotList } from './shot-view'

/** Người đã đăng nhập bị đưa về trang chủ khi mở màn kích hoạt (src/proxy.ts). */
const needsLogout = (path: string) => path === '/kich-hoat'

function StepDetail({ node }: { node: WorkflowNode }) {
  return (
    <div className={`${card} space-y-3`}>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="space-y-1">
          <h4 className="font-bold text-slate-900">
            Bước {node.stepNumber}. {node.title}
          </h4>
          <div className="flex flex-wrap items-center gap-2 text-xs">
            <span className="rounded bg-imperial-100 px-2 py-0.5 font-semibold text-imperial-700">
              Thực hiện: {node.role}
            </span>
            <code className="text-slate-500">{node.screen}</code>
          </div>
        </div>
        {needsLogout(node.screen) ? (
          <span className="text-xs text-slate-500 print:hidden">Mở trên máy chưa đăng nhập</span>
        ) : (
          <Link
            href={node.screen}
            className="gold-gradient rounded-lg px-3 py-2 text-xs font-bold text-slate-900 print:hidden"
          >
            Mở màn hình này
          </Link>
        )}
      </div>
      <div>
        <p className="text-[11px] font-bold uppercase text-slate-500">Mô tả hành động tiêu chuẩn</p>
        <p className="text-sm text-slate-800">{node.action}</p>
      </div>
      <div className={node.shots ? 'grid grid-cols-1 gap-3 md:grid-cols-2' : ''}>
        <div>
          <p className="mb-1 text-[11px] font-bold uppercase text-slate-500">Các bước thực hiện cụ thể</p>
          <ol className="space-y-1.5">
            {node.details.map((d, i) => (
              <li
                key={d}
                className="flex gap-2 rounded-lg border border-slate-100 bg-slate-50 px-3 py-2 text-sm"
              >
                {node.shots && (
                  <span className="flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-rose-600 text-[11px] font-bold text-white">
                    {i + 1}
                  </span>
                )}
                <span>{d}</span>
              </li>
            ))}
          </ol>
        </div>
        {node.shots && <ShotList shots={node.shots} />}
      </div>
      {node.caution && (
        <div className="rounded-lg border border-red-300 bg-red-50 p-3 text-sm text-red-800">
          <p className="flex items-center gap-1.5 font-bold">
            <AlertTriangle className="h-4 w-4" aria-hidden="true" />
            Lưu ý kiểm soát rủi ro &amp; bảo mật
          </p>
          <p>{node.caution}</p>
        </div>
      )}
    </div>
  )
}

export function WorkflowVisualizer({
  workflows,
  selectedId,
  onSelect,
}: {
  workflows: WorkflowDiagram[]
  selectedId: string
  onSelect: (id: string) => void
}) {
  const [step, setStep] = useState(0)
  const wf = workflows.find((w) => w.id === selectedId) ?? workflows[0]
  if (!wf) return null
  const node = wf.nodes[step] ?? wf.nodes[0]

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap gap-2 print:hidden">
        {workflows.map((w) => (
          <button
            key={w.id}
            type="button"
            aria-pressed={w.id === wf.id}
            onClick={() => {
              onSelect(w.id)
              setStep(0)
            }}
            className={pick(w.id === wf.id)}
          >
            <span className="mr-1.5 rounded bg-black/10 px-1.5 py-0.5 font-mono text-[10px]">{w.code}</span>
            {w.title}
          </button>
        ))}
      </div>

      <div className={`${card} flex flex-wrap items-center justify-between gap-3`}>
        <div className="min-w-0 space-y-1">
          <h3 className="text-base font-bold text-slate-900">
            <span className="font-mono text-imperial-600">{wf.code}</span> · {wf.title}
          </h3>
          <p className="text-sm text-slate-600">{wf.description}</p>
          <span className="inline-block rounded bg-amber-100 px-2 py-0.5 text-xs font-semibold text-amber-800">
            Bộ phận chủ trì: {wf.primaryRole}
          </span>
        </div>
        <button
          type="button"
          onClick={() => window.print()}
          className="flex items-center gap-1.5 rounded-lg border border-slate-300 px-3 py-2 text-xs font-semibold hover:bg-slate-100 print:hidden"
        >
          <Printer className="h-4 w-4" aria-hidden="true" />
          In Quy trình (SOP)
        </button>
      </div>

      <ol className="grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-4 print:hidden">
        {wf.nodes.map((n, i) => (
          <li
            key={n.id}
            className={`rounded-xl border bg-white p-3 ${n.id === node?.id ? 'border-imperial-600 ring-2 ring-imperial-600/30' : 'border-slate-200'}`}
          >
            <div className="flex items-center justify-between gap-2">
              <span className="gold-gradient flex h-6 w-6 items-center justify-center rounded-full text-xs font-bold text-slate-900">
                {n.stepNumber}
              </span>
              <span className="flex-1 truncate text-[11px] font-semibold text-slate-500">{n.role}</span>
              {!needsLogout(n.screen) && (
                <Link href={n.screen} className="text-[11px] font-semibold text-imperial-600 underline">
                  Mở
                </Link>
              )}
            </div>
            <button
              type="button"
              onClick={() => setStep(i)}
              className="mt-2 w-full text-left"
              aria-pressed={i === step}
            >
              <span className="block text-sm font-bold text-slate-900">{n.title}</span>
              <span className="block text-xs text-slate-600">{n.action}</span>
              <code className="mt-1 block text-[11px] text-slate-400">{n.screen}</code>
            </button>
          </li>
        ))}
      </ol>

      {node && (
        <div className="print:hidden">
          <StepDetail node={node} />
        </div>
      )}
      {/* Bản in: đủ mọi bước */}
      <div className="hidden space-y-3 print:block">
        {wf.nodes.map((n) => (
          <StepDetail key={n.id} node={n} />
        ))}
      </div>
    </div>
  )
}
