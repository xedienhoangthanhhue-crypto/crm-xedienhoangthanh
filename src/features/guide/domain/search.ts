import type { GuideData } from '../types'

export type Hit = {
  kind: 'workflow' | 'module' | 'rule' | 'role'
  /** Khoá mục để mở đúng chỗ trong tab. */
  id: string
  title: string
  snippet: string
}

/** Không phân biệt hoa/thường và dấu: gõ "bu gio" vẫn ra "bù giờ". */
export function fold(s: string): string {
  return s
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .replace(/đ/gi, 'd')
    .toLowerCase()
}

function match(texts: string[], q: string): string | null {
  return texts.find((t) => fold(t).includes(q)) ?? null
}

export function searchGuide(data: GuideData, query: string): Hit[] {
  const q = fold(query.trim())
  if (!q) return []
  const hits: Hit[] = []
  const add = (kind: Hit['kind'], id: string, title: string, texts: string[]) => {
    const snippet = match(texts, q)
    if (snippet !== null) hits.push({ kind, id, title, snippet })
  }

  for (const w of data.workflows) {
    add('workflow', w.id, `${w.code} · ${w.title}`, [
      w.description,
      w.title,
      w.code,
      ...w.nodes.flatMap((n) => [n.title, n.action, ...n.details, n.caution ?? '']),
    ])
  }
  for (const m of data.modules) {
    add('module', m.id, m.title, [
      m.summary,
      m.title,
      ...m.features.flatMap((f) => [f.name, f.description, ...f.howTo, f.tips ?? '']),
      ...m.faq.flatMap((f) => [f.q, f.a]),
    ])
  }
  for (const g of data.rules) {
    for (const r of g.rules) add('rule', g.id, r.rule, [r.detail, r.rule])
  }
  for (const r of data.roles) {
    add('role', r.key, r.title, [r.description, r.title, ...r.keyResponsibilities])
  }
  return hits
}

/** Tách "(/duong-dan)" ở cuối dòng checklist. */
export function splitRoute(line: string): { text: string; path: string | null } {
  const m = line.match(/^(.*?)\s*\((\/[a-z-]+)\)$/)
  return m?.[1] && m[2] ? { text: m[1], path: m[2] } : { text: line, path: null }
}
