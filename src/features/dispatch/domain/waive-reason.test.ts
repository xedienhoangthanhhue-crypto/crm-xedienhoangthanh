import { describe, expect, it } from 'vitest'
import { checkWaiveReason } from './waive-reason'

describe('checkWaiveReason', () => {
  it('từ chối chữ trên nút và câu cho có', () => {
    for (const s of [
      'xác nhận',
      'Xác nhận.',
      'ok',
      'đồng ý',
      'miễn',
      '   ',
      'abcdefgh',
      'xe hỏng'.slice(0, 5),
    ])
      expect(checkWaiveReason(s)).not.toBeNull()
  })
  it('nhận lý do rõ ràng', () => {
    expect(checkWaiveReason('khách kẹt đường, xe chờ khách chụp ảnh')).toBeNull()
    expect(checkWaiveReason('Xe hỏng giữa đường')).toBeNull()
  })
})
