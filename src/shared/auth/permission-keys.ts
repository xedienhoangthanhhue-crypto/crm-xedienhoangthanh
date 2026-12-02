/** Phải khớp bảng `permissions` (CI test, AGENTS 24). Bổ sung theo từng module. */
export const PERMISSION_KEYS = [] as const
export type PermissionKey = (typeof PERMISSION_KEYS)[number]
