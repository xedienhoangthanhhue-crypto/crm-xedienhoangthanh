import { z } from 'zod'

/** Hình dạng `public.my_access()` (migration 0005). */
export const accessSchema = z.object({
  staff_id: z.string(),
  code: z.string(),
  full_name: z.string(),
  role: z.string(),
  is_leader: z.boolean(),
  permissions: z.array(z.string()),
  aal: z.string(),
})

export type Access = z.infer<typeof accessSchema>
