import { describe, expect, it } from 'vitest'
import { toggleCandidate } from './group-panel'

describe('toggleCandidate', () => {
  it('chọn thêm, bỏ chọn, và không vượt số xe còn thiếu', () => {
    expect(toggleCandidate([], 'A', 2)).toEqual(['A'])
    expect(toggleCandidate(['A'], 'B', 2)).toEqual(['A', 'B'])
    expect(toggleCandidate(['A', 'B'], 'C', 2)).toEqual(['A', 'B'])
    expect(toggleCandidate(['A', 'B'], 'A', 2)).toEqual(['B'])
    expect(toggleCandidate([], 'A', 0)).toEqual([])
  })
})
