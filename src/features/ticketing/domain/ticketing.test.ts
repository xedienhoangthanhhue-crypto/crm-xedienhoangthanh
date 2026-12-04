import { describe, expect, it } from 'vitest'
import { canCancelStatus, splitPhotos } from './ticketing'

describe('ticketing', () => {
  it('tách danh sách ảnh', () => expect(splitPhotos('a.jpg, b.jpg,,')).toEqual(['a.jpg', 'b.jpg']))
  it('rỗng', () => expect(splitPhotos(null)).toEqual([]))
  it('chỉ hủy đơn chưa xong', () => {
    expect(canCancelStatus('Chờ điều xe')).toBe(true)
    expect(canCancelStatus('Đang chạy')).toBe(true)
    expect(canCancelStatus('Hoàn tất')).toBe(false)
    expect(canCancelStatus('Hủy')).toBe(false)
  })
})
