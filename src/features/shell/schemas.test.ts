import { describe, expect, it } from 'vitest'
import { accessSchema } from './schemas'

describe('accessSchema', () => {
  it('nhận đúng dữ liệu my_access() thật (staff_id là số)', () => {
    const real = {
      staff_id: 9,
      code: 'ADMIN',
      full_name: 'Quản trị hệ thống',
      role: 'giam_doc',
      is_leader: false,
      permissions: ['audit.view'],
      aal: 'aal1',
    }
    expect(accessSchema.safeParse(real).success).toBe(true)
  })
})
