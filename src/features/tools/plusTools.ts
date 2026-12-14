import { computed } from 'vue'
import { EARLY_FEATURES, type EarlyFeature } from '@/features/tools/api'
import { useFeatures } from '@/features/tools/features'
import { useBusinessStore } from '@/stores/business'

/** Where each tool opens. */
export const TOOL_ROUTES: Record<EarlyFeature, string> = {
  collect: 'tool-collect',
  branding: 'business-settings',
  oversight: 'tool-day',
  weekly_summary: 'tool-week',
  stock: 'tool-stock',
  loan_record: 'tool-statement',
  branches: 'tool-shops',
  tax: 'tool-tax',
  paper: 'tool-paper',
  pharmacy: 'tool-pharmacy',
}

/** Who may open each tool. The database checks again. */
export const TOOL_ROLES: Record<EarlyFeature, readonly string[]> = {
  collect: ['owner', 'manager', 'staff'],
  branding: ['owner', 'manager'],
  oversight: ['owner', 'manager', 'staff'],
  weekly_summary: ['owner', 'manager', 'staff', 'viewer'],
  stock: ['owner', 'manager', 'staff', 'viewer'],
  loan_record: ['owner'],
  branches: ['owner', 'manager'],
  tax: ['owner', 'manager'],
  paper: ['owner', 'manager', 'staff'],
  pharmacy: ['owner', 'manager', 'staff', 'viewer'],
}

/**
 * The Plus tools this person can open in the open shop. A shop with Azaria Plus has them all (20261219000100);
 * branding lives in Shop details, so it is not listed as a tool.
 */
export function usePlusTools() {
  const business = useBusinessStore()
  const features = useFeatures()
  const tools = computed(() =>
    EARLY_FEATURES.filter((f) => f !== 'branding' && features.has(f) && TOOL_ROLES[f].includes(business.current?.role ?? 'viewer')).map(
      (f) => ({ feature: f, route: TOOL_ROUTES[f] }),
    ),
  )
  return { tools, ensure: features.ensure }
}
