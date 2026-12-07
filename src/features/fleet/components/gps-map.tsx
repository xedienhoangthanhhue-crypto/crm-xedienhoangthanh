'use client'

import 'leaflet/dist/leaflet.css'
import type { DivIcon, LayerGroup, Map as LeafletMap, Marker } from 'leaflet'
import { useEffect, useRef, useState } from 'react'
import { formatDateTime } from '@/shared/lib/format-datetime'
import {
  agoText,
  cleanVehicleCode,
  type FleetCar,
  type GpsPayload,
  gpsLost,
  type MapTone,
  mapTone,
  tripMinutesLeft,
} from '../domain/fleet'

const POLL_MS = 15_000
const PLACES = [
  { name: '🅿️ BÃI XE ĐIỆN THÁI HÒA', lat: 16.4693, lng: 107.5777 },
  { name: '📍 BÃI XE DỊCH VỤ · điểm danh', lat: 16.471338, lng: 107.581577 },
  { name: '📍 BÃI XE TRẦN VĂN KỲ · điểm danh', lat: 16.47569, lng: 107.571145 },
  { name: '🚏 BẾN XE NGUYỄN HOÀNG', lat: 16.466844, lng: 107.582626 },
]
const TONE_COLOR: Record<MapTone, string> = {
  ready: '#059669',
  running: '#2563eb',
  soon: '#d97706',
  over: '#dc2626',
  other: '#64748b',
}
const ESRI = 'https://server.arcgisonline.com/ArcGIS/rest/services'

const esc = (s: string) =>
  s.replace(
    /[&<>"']/g,
    (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c] ?? c,
  )

type Props = { cars: FleetCar[]; className?: string }

/** Bản đồ xe trực tiếp (Leaflet, ảnh vệ tinh Esri). Lấy GPS ngay khi mở, sau đó 15 giây/lần, chỉ khi tab đang mở. */
export function GpsMap({ cars, className = 'h-[420px]' }: Props) {
  const box = useRef<HTMLDivElement>(null)
  const mapRef = useRef<LeafletMap | null>(null)
  const layerRef = useRef<LayerGroup | null>(null)
  const markers = useRef<Map<string, Marker>>(new Map())
  const leaflet = useRef<typeof import('leaflet') | null>(null)
  const [ready, setReady] = useState(false)
  const [gps, setGps] = useState<GpsPayload | null>(null)
  const [error, setError] = useState('')
  const [now, setNow] = useState(() => Date.now())

  // khởi tạo bản đồ
  useEffect(() => {
    let cancelled = false
    ;(async () => {
      const L = (await import('leaflet')).default
      if (cancelled || !box.current || mapRef.current) return
      leaflet.current = L
      const map = L.map(box.current, { zoomControl: true }).setView([16.4693, 107.5777], 15)
      const sat = L.tileLayer(`${ESRI}/World_Imagery/MapServer/tile/{z}/{y}/{x}`, {
        maxZoom: 19,
        attribution: 'Esri',
      })
      const street = L.tileLayer(`${ESRI}/World_Street_Map/MapServer/tile/{z}/{y}/{x}`, {
        maxZoom: 19,
        attribution: 'Esri',
      })
      sat.addTo(map)
      L.control.layers({ 'Ảnh vệ tinh': sat, 'Đường phố': street }).addTo(map)
      for (const p of PLACES) {
        L.circleMarker([p.lat, p.lng], { radius: 5, color: '#7c3aed', weight: 2, fillOpacity: 0.7 })
          .bindTooltip(esc(p.name), {
            permanent: true,
            direction: 'top',
            offset: [0, -6],
            className: 'gps-place',
          })
          .addTo(map)
      }
      layerRef.current = L.layerGroup().addTo(map)
      mapRef.current = map
      setReady(true)
    })()
    return () => {
      cancelled = true
      mapRef.current?.remove()
      mapRef.current = null
      layerRef.current = null
      markers.current.clear()
      setReady(false)
    }
  }, [])

  // lấy GPS: ngay khi mở, rồi 15 giây/lần khi tab đang mở
  useEffect(() => {
    let stop = false
    async function pull() {
      if (document.visibilityState === 'hidden') return
      try {
        const r = await fetch('/api/gps', { cache: 'no-store' })
        const j = (await r.json()) as GpsPayload | { error: string }
        if (stop) return
        if (!r.ok || 'error' in j) {
          setError('error' in j ? j.error : 'GPS đang mất kết nối')
        } else {
          setGps(j)
          setError('')
        }
      } catch {
        if (!stop) setError('GPS đang mất kết nối')
      }
      if (!stop) setNow(Date.now())
    }
    void pull()
    const t = setInterval(pull, POLL_MS)
    const vis = () => {
      if (document.visibilityState === 'visible') void pull()
    }
    document.addEventListener('visibilitychange', vis)
    return () => {
      stop = true
      clearInterval(t)
      document.removeEventListener('visibilitychange', vis)
    }
  }, [])

  // vẽ ghim xe
  useEffect(() => {
    const L = leaflet.current
    const layer = layerRef.current
    if (!ready || !L || !layer || !gps) return
    const byCode = new Map(cars.map((c) => [cleanVehicleCode(c.code), c]))
    const seen = new Set<string>()
    // xe đỗ chung một chỗ (cách nhau chừng 10 m): xếp thành hàng trên màn hình để không đè nhau
    const slot = new Map<string, { i: number; n: number }>()
    const groups = new Map<string, string[]>()
    for (const g of gps.cars) {
      const gk = `${g.lat.toFixed(4)},${g.lng.toFixed(4)}`
      groups.set(gk, [...(groups.get(gk) ?? []), cleanVehicleCode(g.code)])
    }
    for (const list of groups.values()) {
      const sorted = [...list].sort()
      for (let i = 0; i < sorted.length; i++) slot.set(sorted[i] as string, { i, n: sorted.length })
    }
    for (const g of gps.cars) {
      const key = cleanVehicleCode(g.code)
      seen.add(key)
      const car = byCode.get(key)
      const tone = mapTone(car, now)
      const sl = slot.get(key) ?? { i: 0, n: 1 }
      const perRow = Math.min(sl.n, 4)
      const dx = ((sl.i % 4) - (perRow - 1) / 2) * 50
      const dy = Math.floor(sl.i / 4) * 34
      const color = TONE_COLOR[tone]
      const label = esc(g.code)
      const icon: DivIcon = L.divIcon({
        className: 'gps-pin',
        html: `<div style="position:relative;display:flex;flex-direction:column;align-items:center;filter:drop-shadow(0 2px 3px rgba(0,0,0,.55));${tone === 'soon' ? 'animation:pulse 1s infinite;' : ''}"><div style="min-width:44px;box-sizing:border-box;text-align:center;background:${color};color:#fff;border:2px solid #fff;border-radius:8px;padding:2px 6px;font-weight:800;font-size:15px;line-height:20px;white-space:nowrap">${label}</div><div style="width:0;height:0;border-left:7px solid transparent;border-right:7px solid transparent;border-top:8px solid #fff;margin-top:-1px"></div></div>`,
        iconSize: [48, 36],
        iconAnchor: [24 - dx, 36 + dy],
      })
      const left = tripMinutesLeft(car?.trip ?? null, now)
      const lines = [
        `<b>Xe ${esc(g.code)}</b>${g.plate ? ` · ${esc(g.plate)}` : ''}`,
        car
          ? car.trip
            ? `${esc(car.trip.routeName)} · ${car.trip.guests} khách${left === null ? '' : left < 0 ? ` · quá ${-left} phút` : ` · còn ${left} phút`}`
            : esc(car.status)
          : 'Chưa có trong Đội xe',
        car?.battery != null ? `Pin ${car.battery}%` : '',
        `🛰️ ${g.speed > 1 ? `Đang chạy ${Math.round(g.speed)} km/h` : 'Đang đứng'} · hôm nay ${g.dayKm.toFixed(1).replace('.', ',')} km · cập nhật ${esc(agoText(g.at, now))}`,
      ].filter(Boolean)
      const html = lines.join('<br/>')
      const old = markers.current.get(key)
      if (old) {
        old.setLatLng([g.lat, g.lng]).setIcon(icon).setTooltipContent(html)
      } else {
        const m = L.marker([g.lat, g.lng], { icon }).bindTooltip(html, { direction: 'top', offset: [0, -10] })
        m.addTo(layer)
        markers.current.set(key, m)
      }
    }
    for (const [key, m] of markers.current) {
      if (!seen.has(key)) {
        layer.removeLayer(m)
        markers.current.delete(key)
      }
    }
  }, [ready, gps, cars, now])

  const lost = error !== '' || (gps ? gpsLost(gps.at, now, gps.stale) : false)
  const label = error
    ? `⚠ GPS đang mất kết nối — ${error}`
    : !gps
      ? 'Đang lấy vị trí xe…'
      : lost
        ? `⚠ GPS đang mất kết nối · vị trí cuối lúc ${formatDateTime(new Date(gps.at))}`
        : `🛰️ Vị trí thật · Anh Minh GPS · ${gps.cars.length} xe · ${formatDateTime(new Date(gps.at))}`

  return (
    <div>
      <div className="px-4 py-2 border-b border-slate-200 bg-slate-50 flex flex-wrap items-center gap-2 text-xs">
        <b className="text-sm text-slate-900">🗺️ Bản đồ xe trực tiếp</b>
        <span className="px-2 py-0.5 rounded-full bg-emerald-100 text-emerald-800 font-semibold">
          ● Sẵn sàng
        </span>
        <span className="px-2 py-0.5 rounded-full bg-blue-100 text-blue-800 font-semibold">● Đang chạy</span>
        <span className="px-2 py-0.5 rounded-full bg-amber-100 text-amber-800 font-semibold">
          ● Sắp về bãi
        </span>
        <span className="px-2 py-0.5 rounded-full bg-rose-100 text-rose-800 font-semibold">● Quá giờ</span>
        <span className={`ml-auto font-semibold ${lost ? 'text-rose-700' : 'text-amber-700'}`}>{label}</span>
      </div>
      <div ref={box} className={`${className} w-full relative z-0`} />
    </div>
  )
}
