export type ActionResult<T = undefined> =
  | { ok: true; data: T }
  | { ok: false; error: string; fieldErrors?: Record<string, string> }

/** Câu báo khi gọi máy chủ không được (mất 4G / wifi chập chờn). */
export const NETWORK_ERROR = 'Mất mạng hoặc máy chủ chưa trả lời. Kiểm tra 4G/wifi rồi bấm lại.'

/**
 * Gọi Server Action từ trình duyệt mà không văng màn trắng khi mất mạng:
 * lỗi mạng (`Failed to fetch`) đổi thành ActionResult lỗi có câu tiếng Việt.
 */
export async function safeAction<T>(call: Promise<ActionResult<T>>): Promise<ActionResult<T>> {
  try {
    return await call
  } catch {
    return { ok: false, error: NETWORK_ERROR }
  }
}

export const ok = <T>(data: T): ActionResult<T> => ({ ok: true, data })
export const fail = (error: string, fieldErrors?: Record<string, string>): ActionResult<never> =>
  fieldErrors ? { ok: false, error, fieldErrors } : { ok: false, error }
