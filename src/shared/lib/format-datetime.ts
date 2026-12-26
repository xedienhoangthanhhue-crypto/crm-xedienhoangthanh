const TZ = 'Asia/Ho_Chi_Minh'

/** Một helper duy nhất hiển thị thời gian (AGENTS 28). Không in ISO thô. */
export function formatDateTime(value: string | Date | null | undefined): string {
  if (!value) return ''
  const d = typeof value === 'string' ? new Date(value) : value
  if (Number.isNaN(d.getTime())) return ''
  return new Intl.DateTimeFormat('vi-VN', {
    timeZone: TZ,
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).format(d)
}

/** Ngày không kèm giờ: "2026-12-09" → "09/12/2026". */
export function formatDate(day: string): string {
  return day.split('-').reverse().join('/')
}

/** Dạng "HH:mm dd/MM/yyyy" dùng trên vé (giống legacy), giờ Việt Nam. */
export function formatTimeDate(value: string | Date | null | undefined): string {
  if (!value) return ''
  const d = typeof value === 'string' ? new Date(value) : value
  if (Number.isNaN(d.getTime())) return ''
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat('vi-VN', {
      timeZone: TZ,
      day: '2-digit',
      month: '2-digit',
      year: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
      hourCycle: 'h23',
    })
      .formatToParts(d)
      .map((p) => [p.type, p.value]),
  )
  return `${parts.hour}:${parts.minute} ${parts.day}/${parts.month}/${parts.year}`
}

/** Chỉ giờ "HH:mm", giờ Việt Nam. */
export function formatTime(value: string | Date | null | undefined): string {
  return formatTimeDate(value).slice(0, 5)
}

/** Dạng trên vé hóa đơn Viettel: "Ngày 17 tháng 12 năm 2026" + "12:17:25", giờ Việt Nam. */
export function formatLongDateTime(value: string | Date | null | undefined): { date: string; time: string } {
  if (!value) return { date: '', time: '' }
  const d = typeof value === 'string' ? new Date(value) : value
  if (Number.isNaN(d.getTime())) return { date: '', time: '' }
  const p = Object.fromEntries(
    new Intl.DateTimeFormat('vi-VN', {
      timeZone: TZ,
      day: 'numeric',
      month: 'numeric',
      year: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hourCycle: 'h23',
    })
      .formatToParts(d)
      .map((x) => [x.type, x.value]),
  )
  return {
    date: `Ngày ${p.day} tháng ${p.month} năm ${p.year}`,
    time: `${p.hour}:${p.minute}:${p.second}`,
  }
}
