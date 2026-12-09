import type { GuideData } from '../types'
import { modules } from './modules'
import { roles } from './roles'
import { rules } from './rules'
import { workflows } from './workflows'

export const guideData: GuideData = { workflows, roles, modules, rules }
