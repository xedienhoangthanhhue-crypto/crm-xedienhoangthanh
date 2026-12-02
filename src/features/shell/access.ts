import 'server-only'
import { redirect } from 'next/navigation'
import { cache } from 'react'
import { fetchAccess } from './data/get-access'
import { canView, homeHref, type ViewKey } from './domain/nav'

/** Một lần gọi `my_access()` cho mỗi request (layout và trang dùng chung). */
export const getAccess = cache(fetchAccess)

/** Trang gọi hàm này đầu tiên: không có quyền xem màn → về màn đầu tiên được phép. */
export async function requireView(key: ViewKey) {
  const access = await getAccess()
  if (!access) redirect('/')
  if (!canView(key, access.permissions)) redirect(homeHref(access.role, access.permissions) ?? '/')
  return access
}
