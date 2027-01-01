import 'server-only'
import { z } from 'zod'
import { createClient } from '@/lib/supabase/server'

const schema = z.object({
  now: z.string(),
  ready: z.number(),
  tickets: z.array(
    z.object({
      last3: z
        .string()
        .nullable()
        .transform((v) => v ?? ''),
      mask: z.string().default(''),
      created_at: z.string(),
      guests: z.number(),
    }),
  ),
  waitlist: z.array(
    z.object({
      seq: z.number(),
      last3: z
        .string()
        .nullable()
        .transform((v) => v ?? ''),
      mask: z.string().default(''),
      foreign: z.boolean().default(false),
      name: z
        .string()
        .nullable()
        .transform((v) => v ?? '')
        .default(''),
      created_at: z.string(),
      called: z.boolean(),
      guests: z.number().default(1),
    }),
  ),
  returning: z.array(z.object({ car: z.string(), location: z.string().nullable() })),
  running: z.array(z.object({ car: z.string(), started_at: z.string().nullable() })),
})
type Board = z.infer<typeof schema>
export type TvData = Omit<Board, 'waitlist'> & { waitlist: (Board['waitlist'][number] & { key: string })[] }

export async function getTvBoard(): Promise<TvData | null> {
  const supabase = await createClient()
  const { data } = await supabase.rpc('tv_board')
  const p = schema.safeParse(data)
  if (!p.success) return null
  // Số thứ tự = vị trí đang đứng, tự dồn lên. `key` cố định theo từng khách để trang /luot không nhảy sang người khác.
  return {
    ...p.data,
    waitlist: p.data.waitlist.map((w, i) => ({ ...w, seq: i + 1, key: `${w.created_at}|${w.seq}` })),
  }
}
