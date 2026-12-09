/** Mã QR trên vé là đường dẫn `…/ve/<token>`. Trả token, hoặc null nếu không phải vé. Thuần (AGENTS 3). */
export function ticketToken(text: string): string | null {
  const m = /\/ve\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\/?(?:[?#].*)?$/i.exec(
    text.trim(),
  )
  return m?.[1]?.toLowerCase() ?? null
}
