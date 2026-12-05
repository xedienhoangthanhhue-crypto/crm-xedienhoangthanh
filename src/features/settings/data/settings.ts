import 'server-only'
import { createClient } from '@/lib/supabase/server'
import type { Feedback, Matrix, SettingsData } from '../domain/settings'
import { mapFeedback, mapMatrix, mapSettings } from '../schemas'

export async function getSettings(): Promise<SettingsData | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('settings_get')
  return error ? null : mapSettings(data)
}
export async function getMatrix(): Promise<Matrix | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('roles_matrix')
  return error ? null : mapMatrix(data)
}
export async function getFeedback(): Promise<Feedback[] | null> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('feedback_list')
  return error ? null : mapFeedback(data)
}
