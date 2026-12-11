'use client'

import { useState } from 'react'

/** Danh sách dài: hiện N dòng đầu, bấm "Xem thêm" mới hiện tiếp (đỡ nặng điện thoại). */
export function useShowMore<T>(items: T[], step = 20) {
  const [limit, setLimit] = useState(step)
  return {
    visible: items.length > limit ? items.slice(0, limit) : items,
    remaining: Math.max(0, items.length - limit),
    more: () => setLimit((n) => n + step),
  }
}
