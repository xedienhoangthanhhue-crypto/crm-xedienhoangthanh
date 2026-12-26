// Thuần: không import next / react / @supabase (AGENTS 3).

/** Người quầy nhắn để xin hủy bù giờ (chủ chốt 26/12/2026). Điều hành / giám đốc có quyền miễn cũng trả lời được. */
export const WAIVE_APPROVER = 'anh Thạnh'

/** Lý do bất khả kháng hay gặp: bấm là điền sẵn, quầy ghi thêm cho rõ. */
export const FORCE_MAJEURE = [
  'Mưa to, ngập đường',
  'Kẹt xe, cấm đường',
  'Xe hỏng giữa đường',
  'Khách gặp sự cố sức khỏe',
] as const

/** Những "lý do" thực chất là chữ trên nút / câu trả lời cho có. Giữ đồng bộ với migration 0109. */
const FILLER = new Set([
  'xác nhận',
  'xac nhan',
  'xác nhận miễn',
  'xac nhan mien',
  'ok',
  'oke',
  'okay',
  'đồng ý',
  'dong y',
  'miễn',
  'mien',
  'xin miễn',
  'xin mien',
  'duyệt',
  'duyet',
  'không',
  'khong',
  'ko',
  'k',
  'có',
  'co',
  'test',
  'thử',
  'thu',
  'abc',
  'giảm',
  'giam',
  'miễn giảm',
  'mien giam',
  'vâng',
  'dạ',
  'da',
])

/** null = hợp lệ; ngược lại trả câu báo lỗi tiếng Việt. */
export function checkWaiveReason(input: string): string | null {
  const t = input.trim().replace(/\s+/g, ' ')
  const key = t.toLowerCase().replace(/[.,!?;:]+$/g, '')
  if (t.length < 8 || FILLER.has(key) || t.split(' ').length < 2)
    return 'Ghi rõ lý do miễn (ít nhất 2 từ), ví dụ: khách kẹt đường, xe chờ khách chụp ảnh'
  return null
}
