import { z } from 'zod'
import type { CtvReport } from './domain/commission'

const row = z.object({
  code: z.string(),
  name: z.string(),
  active: z.boolean(),
  rate: z.number(),
  leads: z.number(),
  bought: z.number(),
  orders: z.number(),
  cars: z.number(),
  revenue: z.number(),
  done: z.number(),
  commission: z.number(),
  pending_commission: z.number(),
})
const payload = z.object({
  from: z.string(),
  to: z.string(),
  scope: z.enum(['all', 'own']),
  rows: z.array(row),
})

export function mapReport(raw: unknown): CtvReport | null {
  const p = payload.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  return {
    from: d.from,
    to: d.to,
    scope: d.scope,
    rows: d.rows.map(({ pending_commission, ...r }) => ({ ...r, pendingCommission: pending_commission })),
  }
}

export const dateField = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Ngày không đúng')
export const rangeSchema = z.object({ from: dateField, to: dateField })
