import { describe, expect, it } from 'vitest'
import { type Attempt, resend } from './resend'

const noWait = async () => undefined
const lost: Attempt<string> = { kind: 'lost', error: 'Mất mạng' }

function plays(results: Attempt<string>[]) {
  let n = 0
  return {
    send: async () => results[Math.min(n++, results.length - 1)] ?? lost,
    count: () => n,
  }
}

describe('resend', () => {
  it('gửi được ngay thì không gửi thêm', async () => {
    const p = plays([{ kind: 'done', data: 'xong' }])
    expect(await resend(p.send, [1, 1], noWait)).toEqual({ kind: 'done', data: 'xong' })
    expect(p.count()).toBe(1)
  })
  it('rớt mạng hai lần rồi được', async () => {
    const p = plays([lost, lost, { kind: 'done', data: 'xong' }])
    expect(await resend(p.send, [1, 1], noWait)).toEqual({ kind: 'done', data: 'xong' })
    expect(p.count()).toBe(3)
  })
  it('máy chủ từ chối thì dừng, không gửi lại', async () => {
    const p = plays([{ kind: 'refused', error: 'Đơn này không phải của bạn' }])
    expect((await resend(p.send, [1, 1], noWait)).kind).toBe('refused')
    expect(p.count()).toBe(1)
  })
  it('hết số lần thì báo rớt mạng', async () => {
    const p = plays([lost])
    expect(await resend(p.send, [1, 1], noWait)).toEqual(lost)
    expect(p.count()).toBe(3)
  })
})
