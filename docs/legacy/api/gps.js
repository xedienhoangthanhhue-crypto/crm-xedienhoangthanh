// /api/gps — lấy vị trí thật các xe từ GoTrack (Anh Minh GPS) cho CRM.
// Mã API nằm trong biến môi trường GPS_APIKEY, GPS_APIKEY_2... trên Vercel (không đưa vào trang web).
// Chỉ người đã đăng nhập CRM mới gọi được. Gom lượt gọi 15 giây/lần để không bị GoTrack chặn (429).

const SUPABASE_URL = 'https://jqquvutmnpxnhczwtvfq.supabase.co';
const SUPABASE_KEY = 'sb_publishable_1j46fgQi1pbFu1fMy1MBlw_Kax9dsB1'; // khóa công khai, giống trong index.html
const CACHE_MS = 15000;      // lấy mới tối đa 15 giây/lần
const FAIL_COOLDOWN_MS = 30000; // GoTrack lỗi → 30 giây sau mới gọi lại
const TIMEOUT_MS = 8000;     // GoTrack treo quá 8 giây → bỏ

let cache = { at: 0, data: null };
let byCode = {};             // vị trí gần nhất từng xe (giữ lại khi 1 tài khoản lỗi tạm thời)
let lastTry = 0;
let lastFail = 0, lastFailMsg = '';
let pending = null;
let lastAccounts = [];

async function loggedIn(req) {
  const auth = req.headers.authorization || '';
  if (!auth.startsWith('Bearer ')) return false;
  try {
    const r = await fetch(SUPABASE_URL + '/auth/v1/user', { headers: { apikey: SUPABASE_KEY, Authorization: auth }, signal: AbortSignal.timeout(TIMEOUT_MS) });
    return r.ok;
  } catch (e) { return false; }
}

function apiKeys() {
  return Object.keys(process.env).filter(k => /^GPS_APIKEY(_\d+)?$/.test(k)).sort().map(k => process.env[k]).filter(Boolean);
}

async function loadAccount(key) {
  const url = 'https://gps.gotrack.vn/api/v1/tracking-vehicles?apikey=' + encodeURIComponent(key) + '&vehiclePlates=';
  const r = await fetch(url, { headers: { Accept: 'application/json' }, signal: AbortSignal.timeout(TIMEOUT_MS) });
  if (!r.ok) throw Object.assign(new Error('GoTrack trả lỗi ' + r.status), { code: 502 });
  const j = await r.json();
  // GoTrack không báo lỗi khi mã sai, chỉ trả danh sách rỗng
  if (!(j.result || []).length) throw Object.assign(new Error('Mã không đúng hoặc tài khoản không có xe'), { code: 502 });
  return j.result;
}

const toCar = v => ({
  code: String(v.name || '').trim(),           // số xe, trùng mã xe trong CRM (vd "71")
  plate: v.numberPlate || '',
  lat: Number(v.lat), lng: Number(v.lng),
  speed: Number(v.speed) || 0,                 // km/h
  status: v.status || '',                      // run / stop / ...
  statusSec: Number(v.statusDuration) || 0,    // đã đứng yên / chạy bao lâu (giây)
  dayKm: Number(v.dayDistance) || 0,
  at: (Number(v.updatetimeGPS) || 0) * 1000     // giờ thiết bị gửi vị trí gần nhất
});

async function loadCars() {
  const keys = apiKeys();
  if (!keys.length) throw Object.assign(new Error('Chưa cài GPS_APIKEY trên Vercel'), { code: 503 });
  // Gọi lần lượt từng tài khoản (gọi song song dễ bị GoTrack chặn 429)
  const results = [];
  for (const k of keys) {
    try { results.push({ ok: true, value: await loadAccount(k.trim()) }); }
    catch (e) { results.push({ ok: false, reason: e }); }
  }
  lastAccounts = results.map((x, i) => ({ account: i + 1, ok: x.ok, cars: x.ok ? x.value.length : 0, error: x.ok ? undefined : x.reason.message }));
  if (!results.some(x => x.ok)) throw results[0].reason;
  // Gộp: xe của tài khoản lấy được thì cập nhật; xe của tài khoản đang lỗi thì GIỮ vị trí cũ (không mất xe)
  results.filter(x => x.ok).forEach(x => x.value.map(toCar)
    .filter(c => c.code && isFinite(c.lat) && isFinite(c.lng))
    .forEach(c => { byCode[c.code] = c; }));
  return Object.values(byCode);
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (!(await loggedIn(req))) return res.status(401).json({ error: 'Cần đăng nhập CRM' });
  const fresh = cache.data && Date.now() - cache.at <= CACHE_MS;
  // vừa lỗi trong 30 giây → không gọi GoTrack nữa (kể cả khi chưa có dữ liệu nào)
  const cooling = !fresh && lastFail && Date.now() - lastFail < FAIL_COOLDOWN_MS;
  try {
    if (cooling) {
      if (cache.data) return res.status(200).json({ at: cache.at, cars: cache.data, stale: true, accounts: lastAccounts });
      return res.status(502).json({ error: lastFailMsg || 'GoTrack đang lỗi, thử lại sau' });
    }
    if (!fresh) {
      if (!pending) { lastTry = Date.now(); pending = loadCars().finally(() => { pending = null; }); }
      cache = { at: Date.now(), data: await pending };
      lastFail = 0;
    }
    res.status(200).json({ at: cache.at, cars: cache.data, accounts: lastAccounts, stale: false });
  } catch (e) {
    lastFail = Date.now(); lastFailMsg = e.message;
    if (cache.data) return res.status(200).json({ at: cache.at, cars: cache.data, stale: true, accounts: lastAccounts });
    res.status(e.code || 500).json({ error: e.message });
  }
};
