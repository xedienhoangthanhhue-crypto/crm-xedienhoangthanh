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
export type TvData = z.infer<typeof schema>

export async function getTvBoard(): Promise<TvData | null> {
  const supabase = await createClient()
  const { data } = await supabase.rpc('tv_board')
  const p = schema.safeParse(data)
  return p.success ? p.data : null
}
