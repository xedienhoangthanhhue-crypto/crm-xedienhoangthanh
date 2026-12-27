import { describe, expect, it } from 'vitest'
import {
  canCancelStatus,
  canChangeStatus,
  driverNames,
  isPhotoPath,
  photoUrls,
  previewChange,
  punctuality,
  splitPhotos,
} from './ticketing'

describe('ticketing', () => {
  it('tách danh sách ảnh', () => expect(splitPhotos('a.jpg, b.jpg,,')).toEqual(['a.jpg', 'b.jpg']))
  it('link ảnh cố định, nhận cả ảnh vé và ảnh png cũ', () =>
    expect(
      photoUrls(['2026-12-26/HD-1_NS-1_1.jpg', '2026-12-01/ve/HD-1.jpg', '2026-12-01/HD-2.png']),
    ).toEqual([
      '/api/anh/2026-12-26/HD-1_NS-1_1.jpg',
      '/api/anh/2026-12-01/ve/HD-1.jpg',
      '/api/anh/2026-12-01/HD-2.png',
    ]))
  it('đường dẫn lạ thì từ chối', () => {
    for (const p of [
      '',
      'a.jpg',
      '../2026-12-26/a.jpg',
      '2026-12-26/../a.jpg',
      '2026-12-26/a.svg',
      '2026-12-26/a.jpg?x=1',
    ])
      expect(isPhotoPath(p)).toBe(false)
  })
  it('rỗng', () => expect(splitPhotos(null)).toEqual([]))
  it('tên lái xe theo mã, mã lạ thì giữ mã', () => {
    const names = new Map([['NS-01', 'Lái A']])
    expect(driverNames('NS-01', names)).toBe('Lái A')
    expect(driverNames('NS-01, NS-02', names)).toBe('Lái A, NS-02')
    expect(driverNames(null, names)).toBe('')
  })
  it('đúng giờ / trễ theo số phút máy chủ chốt', () => {
    const t = { status: 'Hoàn tất', overtimeMin: 0, durationMin: 60, noOvertime: false }
    expect(punctuality(t)?.label).toBe('Đúng giờ')
    expect(punctuality({ ...t, overtimeMin: 1 })?.label).toBe('Trễ 1 phút')
    expect(punctuality({ ...t, overtimeMin: 16 })).toEqual({ kind: 'tre', label: 'Trễ 16 phút' })
  })
  it('gói ra bến xe, gói không có số phút: không báo trễ', () => {
    const t = { status: 'Hoàn tất', overtimeMin: 20, durationMin: 60, noOvertime: true }
    expect(punctuality(t)?.kind).toBe('khong_tinh')
    expect(punctuality({ ...t, durationMin: null, noOvertime: false })?.kind).toBe('khong_tinh')
  })
  it('chuyến chưa xong thì chưa ghi đúng giờ hay trễ', () => {
    expect(
      punctuality({ status: 'Đang chạy', overtimeMin: 0, durationMin: 60, noOvertime: false }),
    ).toBeNull()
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
