import { existsSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { guideData } from './data/guide-data'
import { searchGuide, splitRoute } from './domain/search'

/** Route có thật = có page.tsx trong một nhóm route của src/app. */
const exists = (path: string) => ['(app)', '(auth)'].some((g) => existsSync(`src/app/${g}${path}/page.tsx`))

const linked = [
  ...guideData.workflows.flatMap((w) => w.nodes.map((n) => n.screen)),
  ...guideData.roles.flatMap((r) => r.allowedRoutes.map((a) => a.path)),
  ...guideData.roles.flatMap((r) => r.dailyChecklist.map((l) => splitRoute(l).path ?? '')),
  ...guideData.modules.map((m) => m.route),
  ...guideData.rules.flatMap((g) => g.rules.map((r) => r.where ?? '')),
].filter((p) => p !== '')

describe('cẩm nang', () => {
  it('mọi đường dẫn trong tài liệu đều có trang thật', () => {
    expect([...new Set(linked)].filter((p) => !exists(p))).toEqual([])
  })

  it('đủ 9 vai trò, mỗi dòng checklist mở được màn của chính vai trò đó', () => {
    expect(guideData.roles).toHaveLength(9)
    for (const r of guideData.roles) {
      const allowed = r.allowedRoutes.map((a) => a.path)
      for (const line of r.dailyChecklist) {
        const { path } = splitRoute(line)
        expect(path, line).not.toBeNull()
        expect(allowed, `${r.key}: ${line}`).toContain(path)
      }
    }
  })

  it('mã SOP không trùng, khoá hiển thị không trùng', () => {
    const unique = (list: string[]) => expect(new Set(list).size).toBe(list.length)
    unique(guideData.workflows.map((w) => w.code))
    unique(guideData.workflows.map((w) => w.id))
    unique(guideData.modules.map((m) => m.id))
    unique(guideData.rules.flatMap((g) => g.rules.map((r) => r.rule)))
  })

  it('tìm không phân biệt hoa thường và dấu', () => {
    const kinds = new Set(searchGuide(guideData, 'BU GIO').map((h) => h.kind))
    expect(kinds).toEqual(new Set(['workflow', 'module', 'rule', 'role']))
    expect(searchGuide(guideData, '   ')).toEqual([])
    expect(searchGuide(guideData, 'zzzz')).toEqual([])
  })
})
