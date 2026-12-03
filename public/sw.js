// Service worker Hoàng Thành CRM: CHỈ cache vỏ giao diện (file tĩnh bất biến của Next + biểu tượng).
// KHÔNG cache trang, API, ảnh hay bất kỳ dữ liệu đơn / SĐT / toạ độ nào (AGENTS 9).
const CACHE = 'ht-shell-v1'

self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  )
})

self.addEventListener('fetch', (event) => {
  const req = event.request
  if (req.method !== 'GET') return
  const url = new URL(req.url)
  if (url.origin !== self.location.origin) return
  const isShell = url.pathname.startsWith('/_next/static/') || url.pathname === '/icon.svg'
  if (!isShell) return // mọi thứ khác đi thẳng mạng
  event.respondWith(
    caches.open(CACHE).then(async (cache) => {
      const hit = await cache.match(req)
      if (hit) return hit
      const res = await fetch(req)
      if (res.ok) cache.put(req, res.clone())
      return res
    }),
  )
})
