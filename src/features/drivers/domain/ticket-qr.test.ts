import { describe, expect, it } from 'vitest'
import { ticketToken } from './ticket-qr'

const id = '3f2b8c1a-9d4e-4a77-8b1c-0a5e6f7d8c90'

describe('mã trên vé', () => {
  it('đọc token từ đường dẫn vé', () => {
    expect(ticketToken(`https://crm.example/ve/${id}`)).toBe(id)
    expect(ticketToken(` https://crm.example/ve/${id.toUpperCase()}/ `)).toBe(id)
  })
  it('mã khác thì bỏ', () => {
    expect(ticketToken('https://img.vietqr.io/image/abc.png')).toBeNull()
    expect(ticketToken(id)).toBeNull()
    expect(ticketToken(`https://crm.example/ve/${id}/them`)).toBeNull()
    expect(ticketToken('')).toBeNull()
  })
})
