import { describe, expect, it } from 'vitest'
import { teamStatus, toggleCandidate } from './group-panel'

describe('teamStatus', () => {
  it('đủ ghi đủ, thiếu ghi thiếu, vé lẻ không ghi', () => {
    expect(teamStatus({ size: 2, remaining: 0, cars: ['22', '76'] })).toEqual({
      full: true,
      text: 'Đoàn đã đủ 2 xe: xe 22, xe 76. Không cần mời thêm.',
    })
    expect(teamStatus({ size: 3, remaining: 2, cars: ['22'] })).toEqual({
      full: false,
      text: 'Đoàn 3 xe, còn thiếu 2 xe. Đã có: xe 22.',
    })
    expect(teamStatus({ size: 1, remaining: 0, cars: ['22'] })).toBeNull()
    expect(teamStatus(null)).toBeNull()
  })
})

describe('toggleCandidate', () => {
  it('chọn thêm, bỏ chọn, và không vượt số xe còn thiếu', () => {
    expect(toggleCandidate([], 'A', 2)).toEqual(['A'])
    expect(toggleCandidate(['A'], 'B', 2)).toEqual(['A', 'B'])
    expect(toggleCandidate(['A', 'B'], 'C', 2)).toEqual(['A', 'B'])
    expect(toggleCandidate(['A', 'B'], 'A', 2)).toEqual(['B'])
    expect(toggleCandidate([], 'A', 0)).toEqual([])
  })
})
