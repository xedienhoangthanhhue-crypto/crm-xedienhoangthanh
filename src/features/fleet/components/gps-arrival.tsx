'use client'

import { useEffect, useRef } from 'react'
import type { CarWherePayload } from '@/shared/lib/car-where'
import { useGpsFeed } from '@/shared/lib/use-gps-feed'
import { useToast } from '@/shared/ui/toast'
import { gpsArrivedAction } from '../actions'

const POLL_MS = 30_000

/**
 * Chạy ngầm, không hiện gì: GPS thấy xe đứng ở bãi Thái Hòa thì tự ghi xe đã về bãi, lái xe khỏi bấm.
 * `myCar`: màn lái xe, chỉ ghi xe của mình và báo cho lái xe biết. Không có `myCar`: quầy / điều hành / giám đốc, ghi mọi xe.
 */
export function GpsArrival({ myCar }: { myCar?: string }) {
  const toast = useToast()
  const { gps } = useGpsFeed<CarWherePayload>('/api/gps/ve-bai', POLL_MS)
  const busy = useRef(false)
  useEffect(() => {
    const cars = (gps?.arrived ?? []).filter((c) => !myCar || c.code === myCar)
    if (cars.length === 0 || busy.current) return
    busy.current = true
    gpsArrivedAction({ cars })
      .then((res) => {
        if (myCar && res.ok && res.data.cars.includes(myCar))
          toast(`GPS thấy xe ${myCar} đã về bãi, hệ thống tự ghi rồi.`, 'success')
      })
      // mất mạng: lần sau (30 giây) thử lại
      .catch(() => undefined)
      .finally(() => {
        busy.current = false
      })
  }, [gps, myCar, toast])
  return null
}
