/** Kết quả một lần gửi: xong, từ chối hẳn (gửi lại cũng vậy), hoặc rớt mạng (nên gửi lại). */
export type Attempt<T> =
  | { kind: 'done'; data: T }
  | { kind: 'refused'; error: string }
  | { kind: 'lost'; error: string }

/** Gửi lại khi rớt mạng, tối đa `waits.length + 1` lần, nghỉ `waits[i]` ms giữa hai lần. */
export async function resend<T>(
  send: () => Promise<Attempt<T>>,
  waits: readonly number[],
  sleep: (ms: number) => Promise<void> = (ms) => new Promise((r) => setTimeout(r, ms)),
): Promise<Attempt<T>> {
  let last = await send()
  for (const ms of waits) {
    if (last.kind !== 'lost') return last
    await sleep(ms)
    last = await send()
  }
  return last
}
