import { describe, expect, it } from 'vitest'
import { canCancelStatus, canChangeStatus, driverNames, previewChange, splitPhotos } from './ticketing'

describe('ticketing', () => {
  it('tách danh sách ảnh', () => expect(splitPhotos('a.jpg, b.jpg,,')).toEqual(['a.jpg', 'b.jpg']))
  it('rỗng', () => expect(splitPhotos(null)).toEqual([]))
  it('tên lái xe theo mã, mã lạ thì giữ mã', () => {
    const names = new Map([['NS-01', 'Lái A']])
    expect(driverNames('NS-01', names)).toBe('Lái A')
    expect(driverNames('NS-01, NS-02', names)).toBe('Lái A, NS-02')
    expect(driverNames(null, names)).toBe('')
  })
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
