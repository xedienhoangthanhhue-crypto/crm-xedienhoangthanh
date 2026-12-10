export type IconName =
  | 'ticket'
  | 'bus'
  | 'car'
  | 'wallet'
  | 'users'
  | 'settings'
  | 'chart'
  | 'handshake'
  | 'shield'
  | 'clock'
  | 'calculator'
  | 'wrench'
  | 'steering'
  | 'crown'
  | 'flag'

/** Ảnh chụp màn hình minh hoạ (file trong public/huong-dan). Số đỏ trên ảnh khớp số thứ tự các bước. */
export type GuideShot = { src: string; alt: string; width: number; height: number }

export type WorkflowNode = {
  id: string
  stepNumber: number
  title: string
  role: string
  action: string
  screen: string
  details: string[]
  caution?: string
  shots?: GuideShot[]
}

export type WorkflowDiagram = {
  id: string
  code: string
  title: string
  description: string
  primaryRole: string
  nodes: WorkflowNode[]
}

export type RoleGuide = {
  key: string
  title: string
  badge: string
  badgeColor: string
  iconName: IconName
  description: string
  keyResponsibilities: string[]
  allowedRoutes: { path: string; label: string; desc: string }[]
  prohibitedActions: string[]
  /** Dòng có "(/route)" ở cuối thì hiện kèm link mở màn hình. */
  dailyChecklist: string[]
  securityNote: string
}

export type ModuleGuide = {
  id: string
  title: string
  route: string
  iconName: IconName
  summary: string
  rolesInvolved: string[]
  features: { name: string; description: string; howTo: string[]; tips?: string; shots?: GuideShot[] }[]
  faq: { q: string; a: string }[]
}

export type RuleGroup = {
  id: string
  title: string
  iconName: IconName
  rules: { rule: string; detail: string; where?: string }[]
}

export type GuideData = {
  workflows: WorkflowDiagram[]
  roles: RoleGuide[]
  modules: ModuleGuide[]
  rules: RuleGroup[]
}
