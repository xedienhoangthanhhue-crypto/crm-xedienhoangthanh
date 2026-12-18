import { describe, expect, it } from 'vitest'
import { canCancelStatus, canChangeStatus, elapsedMin, previewChange, splitPhotos } from './ticketing'

describe('ticketing', () => {
  it('tách danh sách ảnh', () => expect(splitPhotos('a.jpg, b.jpg,,')).toEqual(['a.jpg', 'b.jpg']))
  it('rỗng', () => expect(splitPhotos(null)).toEqual([]))
  it('chỉ hủy khi xe chưa chạy', () => {
    expect(canCancelStatus('Chờ điều xe')).toBe(true)
    expect(canCancelStatus('Đang chạy')).toBe(false)
    expect(canCancelStatus('Hoàn tất')).toBe(false)
    expect(canCancelStatus('Hủy')).toBe(false)
  })
})

describe('đổi gói / số khách', () => {
  it('xem trước tiền = giá × ceil(khách / 7)', () => {
    expect(previewChange(300000, 7)).toEqual({ vehicles: 1, amount: 300000 })
    expect(previewChange(300000, 8)).toEqual({ vehicles: 2, amount: 600000 })
    expect(previewChange(500000, 15)).toEqual({ vehicles: 3, amount: 1500000 })
  })
  it('chỉ đổi khi chưa chạy', () => {
    expect(canChangeStatus('Chờ điều xe')).toBe(true)
    expect(canChangeStatus('Đang chạy')).toBe(false)
    expect(canChangeStatus('Hoàn tất')).toBe(false)
  })
})

describe('số phút đã chạy', () => {
  const start = '2026-12-18T08:00:00.000Z'
  const t = new Date(start).getTime()
  it('làm tròn lên theo phút', () => {
    expect(elapsedMin(start, t)).toBe(0)
    expect(elapsedMin(start, t + 1000)).toBe(1)
    expect(elapsedMin(start, t + 12 * 60000)).toBe(12)
    expect(elapsedMin(start, t + 12 * 60000 + 1)).toBe(13)
  })
  it('đồng hồ máy lệch về trước không ra số âm', () => {
    expect(elapsedMin(start, t - 5 * 60000)).toBe(0)
  })
})
