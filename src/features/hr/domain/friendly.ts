/** Câu chữ thân thiện cho màn VÀO CA: thuần, không phụ thuộc next / react / supabase (AGENTS 3). */

/** Tên gọi thân mật: từ cuối của họ tên ("Mai Xuân An" → "An"). Rỗng thì "bạn". */
export function shortName(fullName: string | null | undefined): string {
  const parts = (fullName ?? '').trim().split(/\s+/).filter(Boolean)
  return parts.length > 0 ? (parts[parts.length - 1] as string) : 'bạn'
}

const JOKES = [
  'Pin xe đã đầy, giờ chỉ còn thiếu pin nụ cười của bạn thôi 😄',
  'Khách đang chờ, xe đang chờ, chỉ còn thiếu mỗi bạn nữa là đủ bộ!',
  'Cà phê xong chưa? Xong rồi thì bấm VÀO CA nào ☕',
  'Hôm nay chúc bạn chạy mát tay, khách đông, tip dày 🍀',
  'Đến sớm không phải để gặp khách, mà để chọn chiếc xe đẹp nhất 😎',
  'Xe điện êm như ru, chở khách vui như Tết 🎉',
  'Nghỉ ngơi đủ rồi, ra quân thôi nào, Huế đang đợi bạn!',
]

/** Một câu vui theo ngày (yyyy-mm-dd): cả ngày giữ một câu, mai đổi câu khác. */
export function dailyJoke(day: string): string {
  const n = Number(day.slice(8, 10)) || 0
  return JOKES[n % JOKES.length] as string
}

export type Gender = 'nam' | 'nu' | null

/** Xưng hô: "anh An", "chị Thư"; chưa biết giới tính thì chỉ gọi tên ("An"). */
export function callName(gender: Gender, fullName: string | null | undefined): string {
  const n = shortName(fullName)
  if (n === 'bạn') return n
  return gender === 'nam' ? `anh ${n}` : gender === 'nu' ? `chị ${n}` : n
}

/** Màn VÀO CA là màn đầu ca nên luôn chào buổi sáng (chủ chốt 15/12/2026). */
export const GREETING = 'Chào buổi sáng'

/** Lời nhắn nhẹ nhàng khi vào ca trễ (chủ chốt 15/12/2026). Chưa biết giới tính thì không xưng anh / chị. */
export function lateMessage(gender: Gender, fullName: string | null | undefined, lateMin: number): string {
  const call = callName(gender, fullName)
  const self = gender === 'nam' ? 'anh' : gender === 'nu' ? 'chị' : ''
  const next = self ? `lần sau ${self} đi sớm hơn nhé` : 'lần sau đi sớm hơn nhé'
  return `Hôm nay ${call} đi trễ ${lateMin} phút nè, nhưng không sao đâu nha, ${next} 😊`
}
