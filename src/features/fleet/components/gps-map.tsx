'use client'

import 'leaflet/dist/leaflet.css'
import type { CircleMarker, DivIcon, LayerGroup, Map as LeafletMap, Marker } from 'leaflet'
import { useEffect, useRef, useState } from 'react'
import { formatDateTime } from '@/shared/lib/format-datetime'
import {
  agoText,
  cleanVehicleCode,
  type FleetCar,
  type GpsCar,
  type GpsPayload,
  gpsLost,
  type MapTone,
  mapTone,
  parkedAt,
  tripMinutesLeft,
} from '../domain/fleet'

const POLL_MS = 15_000
// `dir`: ô danh sách xe của bãi nằm phía nào so với điểm bãi. Chọn hướng "quay lưng" vào nhau để các ô không chồng lên nhau.
const PLACES = [
  { id: 'th', name: '🅿️ BÃI XE ĐIỆN THÁI HÒA', lat: 16.4693, lng: 107.5777, dir: 'left' },
  { id: 'dv', name: '📍 BÃI XE DỊCH VỤ · điểm danh', lat: 16.471338, lng: 107.581577, dir: 'right' },
  { id: 'tvk', name: '📍 BÃI XE TRẦN VĂN KỲ · điểm danh', lat: 16.47569, lng: 107.571145, dir: 'top' },
  { id: 'bx', name: '🚏 BẾN XE NGUYỄN HOÀNG', lat: 16.466844, lng: 107.582626, dir: 'right' },
] as const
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

/** Các dòng thông tin một xe (chữ thường, chưa escape). */
function carLines(g: GpsCar, car: FleetCar | undefined, now: number): string[] {
  const left = tripMinutesLeft(car?.trip ?? null, now)
  return [
    `Xe ${g.code}${g.plate ? ` · ${g.plate}` : ''}`,
    car
      ? car.trip
        ? `${car.trip.routeName} · ${car.trip.guests} khách${left === null ? '' : left < 0 ? ` · quá ${-left} phút` : ` · còn ${left} phút`}`
        : car.status
      : 'Chưa có trong Đội xe',
    car?.battery != null ? `Pin ${car.battery}%` : '',
    `🛰️ ${g.speed > 1 ? `Đang chạy ${Math.round(g.speed)} km/h` : 'Đang đứng'} · hôm nay ${g.dayKm.toFixed(1).replace('.', ',')} km · cập nhật ${agoText(g.at, now)}`,
  ].filter(Boolean)
}

const chip = (code: string, tone: MapTone, title: string) =>
  `<span title="${esc(title)}" style="display:inline-block;min-width:40px;box-sizing:border-box;text-align:center;background:${TONE_COLOR[tone]};color:#fff;border-radius:7px;padding:2px 6px;font-weight:800;font-size:15px;line-height:20px;cursor:default;${tone === 'soon' ? 'animation:pulse 1s infinite;' : ''}">${esc(code)}</span>`

type Props = { cars: FleetCar[]; className?: string }

/** Bản đồ xe trực tiếp (Leaflet, ảnh vệ tinh Esri). Lấy GPS ngay khi mở, sau đó 15 giây/lần, chỉ khi tab đang mở. */
export function GpsMap({ cars, className = 'h-[420px]' }: Props) {
  const box = useRef<HTMLDivElement>(null)
  const mapRef = useRef<LeafletMap | null>(null)
  const layerRef = useRef<LayerGroup | null>(null)
  const placeRefs = useRef<Map<string, CircleMarker>>(new Map())
  const markers = useRef<Map<string, Marker>>(new Map())
  const leaflet = useRef<typeof import('leaflet') | null>(null)
  const [ready, setReady] = useState(false)
  const [gps, setGps] = useState<GpsPayload | null>(null)
  const [error, setError] = useState('')
  const [now, setNow] = useState(() => Date.now())
  const [zoom, setZoom] = useState(15)
  const [big, setBig] = useState(false)

  // khởi tạo bản đồ
  useEffect(() => {
    let cancelled = false
    ;(async () => {
      const L = (await import('leaflet')).default
      if (cancelled || !box.current || mapRef.current) return
      leaflet.current = L
      const map = L.map(box.current, { zoomControl: true, minZoom: 13 })
      // mở ra thấy đủ 4 bãi, chừa chỗ cho ô danh sách xe (trên: Trần Văn Kỳ, trái: Thái Hòa, phải: Dịch vụ / Bến xe)
      map.fitBounds(L.latLngBounds(PLACES.map((p) => [p.lat, p.lng])), {
        paddingTopLeft: [150, 130],
        paddingBottomRight: [220, 40],
        maxZoom: 15,
      })
      // Ảnh Esri ở Huế chỉ nét tới mức 18: phóng sâu hơn thì phóng ảnh mức 18 lên, không hiện ô trống "chưa có ảnh"
      const sat = L.tileLayer(`${ESRI}/World_Imagery/MapServer/tile/{z}/{y}/{x}`, {
        maxZoom: 20,
        maxNativeZoom: 18,
        attribution: 'Esri',
      })
      const street = L.tileLayer(`${ESRI}/World_Street_Map/MapServer/tile/{z}/{y}/{x}`, {
        maxZoom: 20,
        maxNativeZoom: 18,
        attribution: 'Esri',
      })
      sat.addTo(map)
      L.control.layers({ 'Ảnh vệ tinh': sat, 'Đường phố': street }).addTo(map)
      for (const p of PLACES) {
        const m = L.circleMarker([p.lat, p.lng], {
          radius: 6,
          color: '#fff',
          weight: 2,
          fillColor: '#7c3aed',
          fillOpacity: 1,
        })
          .bindTooltip(`<b>${esc(p.name)}</b>`, {
            permanent: true,
            interactive: true,
            direction: p.dir,
            offset:
              p.dir === 'left' ? [-8, 0] : p.dir === 'right' ? [8, 0] : p.dir === 'top' ? [0, -8] : [0, 8],
            className: 'gps-place',
          })
          .addTo(map)
        placeRefs.current.set(p.id, m)
      }
      layerRef.current = L.layerGroup().addTo(map)
      mapRef.current = map
      map.on('zoomend', () => setZoom(map.getZoom()))
      setReady(true)
    })()
    return () => {
      cancelled = true
      mapRef.current?.remove()
      mapRef.current = null
      layerRef.current = null
      markers.current.clear()
      placeRefs.current.clear()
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

  // vẽ xe
  useEffect(() => {
    const L = leaflet.current
    const layer = layerRef.current
    const map = mapRef.current
    if (!ready || !L || !layer || !map || !gps) return
    const byCode = new Map(cars.map((c) => [cleanVehicleCode(c.code), c]))
    const sorted = [...gps.cars].sort((a, b) =>
      cleanVehicleCode(a.code).localeCompare(cleanVehicleCode(b.code), 'vi', { numeric: true }),
    )

    // 1) Xe đứng yên ở bãi: gom vào ô của bãi (danh sách số xe), không cắm ghim chồng lên nhau
    const atPlace = new Map<string, string[]>()
    const loose: GpsCar[] = []
    for (const g of sorted) {
      const p = parkedAt(g, PLACES)
      if (!p) {
        loose.push(g)
        continue
      }
      const car = byCode.get(cleanVehicleCode(g.code))
      const list = atPlace.get(p.id) ?? []
      list.push(chip(g.code, mapTone(car, now), carLines(g, car, now).join('\n')))
      atPlace.set(p.id, list)
    }
    for (const p of PLACES) {
      const chips = atPlace.get(p.id) ?? []
      const cols = Math.min(chips.length, 6)
      const body = chips.length
        ? `<div style="display:grid;grid-template-columns:repeat(${cols},auto);gap:4px;margin-top:5px">${chips.join('')}</div>`
        : ''
      placeRefs.current
        .get(p.id)
        ?.setTooltipContent(
          `<b>${esc(p.name)}</b>${chips.length ? ` <span style="color:#475569">· ${chips.length} xe</span>` : ''}${body}`,
        )
    }

    // 2) Xe ngoài bãi (đang chạy, đỗ dọc đường): ghim theo vị trí thật. Xe sát nhau trên MÀN HÌNH thì xếp lưới để không đè.
    // mức phóng đổi thì vị trí trên màn hình đổi: tính lại nhóm (phóng rất sâu thì xe cách nhau vài mét vẫn tách)
    const near = zoom >= 19 ? 44 : 52
    const clusters: { pt: { x: number; y: number }; lat: number; lng: number; keys: string[] }[] = []
    for (const g of loose) {
      const pt = map.latLngToLayerPoint([g.lat, g.lng])
      const hit = clusters.find((c) => Math.hypot(c.pt.x - pt.x, c.pt.y - pt.y) < near)
      if (hit) hit.keys.push(cleanVehicleCode(g.code))
      else clusters.push({ pt, lat: g.lat, lng: g.lng, keys: [cleanVehicleCode(g.code)] })
    }
    const slot = new Map<string, { i: number; n: number; lat: number; lng: number }>()
    for (const c of clusters) {
      for (const [i, k] of c.keys.entries()) slot.set(k, { i, n: c.keys.length, lat: c.lat, lng: c.lng })
    }
    const seen = new Set<string>()
    for (const g of loose) {
      const key = cleanVehicleCode(g.code)
      seen.add(key)
      const car = byCode.get(key)
      const tone = mapTone(car, now)
      const sl = slot.get(key) ?? { i: 0, n: 1, lat: g.lat, lng: g.lng }
      const cols = Math.min(sl.n, 4)
      const dx = ((sl.i % cols) - (cols - 1) / 2) * 50
      const dy = Math.floor(sl.i / cols) * 34
      const icon: DivIcon = L.divIcon({
        className: 'gps-pin',
        html: `<div style="position:relative;display:flex;flex-direction:column;align-items:center;filter:drop-shadow(0 2px 3px rgba(0,0,0,.55));${tone === 'soon' ? 'animation:pulse 1s infinite;' : ''}"><div style="min-width:44px;box-sizing:border-box;text-align:center;background:${TONE_COLOR[tone]};color:#fff;border:2px solid #fff;border-radius:8px;padding:2px 6px;font-weight:800;font-size:15px;line-height:20px;white-space:nowrap">${esc(g.code)}</div><div style="width:0;height:0;border-left:7px solid transparent;border-right:7px solid transparent;border-top:8px solid #fff;margin-top:-1px"></div></div>`,
        iconSize: [48, 36],
        iconAnchor: [24 - dx, 36 + dy],
      })
      const html = carLines(g, car, now)
        .map((l, i) => (i === 0 ? `<b>${esc(l)}</b>` : esc(l)))
        .join('<br/>')
      const old = markers.current.get(key)
      if (old) {
        old.setLatLng([sl.lat, sl.lng]).setIcon(icon).setTooltipContent(html)
      } else {
        const m = L.marker([sl.lat, sl.lng], { icon }).bindTooltip(html, {
          direction: 'top',
          offset: [0, -10],
        })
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
  }, [ready, gps, cars, now, zoom])

  // phóng to toàn màn hình: Leaflet phải đo lại khung; Esc để thu nhỏ
  useEffect(() => {
    mapRef.current?.invalidateSize()
    if (!big) return
    const esc = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setBig(false)
    }
    document.addEventListener('keydown', esc)
    return () => document.removeEventListener('keydown', esc)
  }, [big])

  const lost = error !== '' || (gps ? gpsLost(gps.at, now, gps.stale) : false)
  const label = error
    ? `⚠ GPS đang mất kết nối — ${error}`
    : !gps
      ? 'Đang lấy vị trí xe…'
      : lost
        ? `⚠ GPS đang mất kết nối · vị trí cuối lúc ${formatDateTime(new Date(gps.at))}`
        : `🛰️ Vị trí thật · Anh Minh GPS · ${gps.cars.length} xe · ${formatDateTime(new Date(gps.at))}`

  return (
    <div className={big ? 'fixed inset-0 z-[60] flex flex-col bg-white' : ''}>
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
        <span className="px-2 py-0.5 rounded-full bg-slate-200 text-slate-700 font-semibold">● Khác</span>
        <span className={`ml-auto font-semibold ${lost ? 'text-rose-700' : 'text-amber-700'}`}>{label}</span>
        <button
          type="button"
          onClick={() => setBig((v) => !v)}
          className="px-3 py-1.5 rounded-lg border border-slate-300 bg-white font-bold text-slate-800 hover:bg-slate-100"
        >
          {big ? '✕ Thu nhỏ' : '⛶ Phóng to bản đồ'}
        </button>
      </div>
      {/* Khung đổi cỡ nằm NGOÀI: thẻ của Leaflet giữ className cố định, React không xoá lớp "leaflet-container" */}
      <div className={big ? 'flex-1 min-h-0' : className}>
        <div ref={box} className="h-full w-full relative z-0" />
      </div>
    </div>
  )
}
