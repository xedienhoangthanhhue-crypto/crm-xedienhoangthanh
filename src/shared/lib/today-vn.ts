/** "Hôm nay" theo giờ Việt Nam, dạng yyyy-mm-dd (AGENTS 28). Quyết định ghi dữ liệu vẫn do máy chủ DB tính. */
export function todayVn(now: Date = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh' }).format(now)
}
