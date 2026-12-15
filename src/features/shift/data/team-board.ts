import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { Board } from '../domain/shift'
import { dayField, mapBoard } from '../schemas'

/** Ca làm của TỔ mình (máy chủ lọc theo tổ của tổ trưởng, kiểm quyền team.view trong DB). Lỗi → null. */
export async function getTeamBoard(day?: string): Promise<Board | null> {
  const ok = day && dayField.safeParse(day).success ? day : undefined
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('team_board', ok ? { p_day: ok } : {})
  return error ? null : mapBoard(data)
}
