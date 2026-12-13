import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { Board } from '../domain/shift'
import { dayField, mapBoard } from '../schemas'

/** Ca làm trong ngày qua RPC (kiểm quyền shift.view trong DB). Lỗi quyền / mạng → null. */
export async function getShiftBoard(day?: string): Promise<Board | null> {
  const ok = day && dayField.safeParse(day).success ? day : undefined
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('shift_board', ok ? { p_day: ok } : {})
  return error ? null : mapBoard(data)
}
