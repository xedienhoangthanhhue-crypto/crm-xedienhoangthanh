import { getStaff } from '@/features/hr/server'
import { SettingsScreen } from '@/features/settings'
import { getFeedback, getMatrix, getSettings } from '@/features/settings/server'
import { requireView } from '@/features/shell'

export default async function CaiDatPage() {
  const access = await requireView('settings')
  const has = (k: string) => access.permissions.includes(k)
  const canRoles = has('settings.roles')
  const canQuality = has('quality.create') || has('quality.manage')
  const [settings, matrix, feedback, staff] = await Promise.all([
    has('settings.general') || has('settings.bank_accounts') ? getSettings() : null,
    canRoles ? getMatrix() : null,
    canQuality ? getFeedback() : null,
    canRoles && has('hr.view') ? getStaff() : null,
  ])
  return (
    <SettingsScreen
      settings={settings}
      matrix={matrix}
      feedback={feedback}
      staff={(staff ?? []).filter((s) => s.active).map((s) => ({ code: s.code, name: s.name }))}
      canRoles={canRoles}
      canBank={has('settings.bank_accounts')}
      canGeneral={has('settings.general')}
      canAudit={has('audit.view')}
      canQualityCreate={has('quality.create')}
      canQualityManage={has('quality.manage')}
    />
  )
}
