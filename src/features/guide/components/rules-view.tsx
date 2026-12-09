import Link from 'next/link'
import type { RuleGroup } from '../types'
import { card, GuideIcon } from './icons'

export function RulesView({ groups }: { groups: RuleGroup[] }) {
  return (
    <div className="grid grid-cols-1 items-start gap-3 lg:grid-cols-2">
      {groups.map((g) => (
        <section key={g.id} className={card}>
          <h3 className="mb-2 flex items-center gap-2 font-bold text-slate-900">
            <GuideIcon name={g.iconName} />
            {g.title}
          </h3>
          <dl className="divide-y divide-slate-100">
            {g.rules.map((r) => (
              <div key={r.rule} className="py-2">
                <dt className="text-sm font-semibold text-slate-900">{r.rule}</dt>
                <dd className="text-sm text-slate-600">
                  {r.detail}{' '}
                  {r.where?.startsWith('/') ? (
                    <Link href={r.where} className="font-mono text-[11px] text-imperial-600 underline">
                      {r.where}
                    </Link>
                  ) : (
                    r.where
                  )}
                </dd>
              </div>
            ))}
          </dl>
        </section>
      ))}
    </div>
  )
}
