import jsQR from 'jsqr'

/**
 * Đọc mã từ một khung video, mỗi khung thử một cách, xoay vòng:
 * 0 — giữa khung ở độ nét gốc (lái xe đưa mã vào ô xanh, mã nhỏ vẫn đủ nét);
 * 1 — giữa khung thu nhỏ (trời tối ảnh nhiều hạt, thu nhỏ thì hạt mịn đi, đọc được);
 * 2 — cả khung (mã nằm lệch hoặc đưa quá gần).
 */
export function decodeFrame(
  source: CanvasImageSource,
  width: number,
  height: number,
  round: number,
): string | null {
  if (!width || !height) return null
  const way = round % 3
  if (way === 2) return readRegion(source, 0, 0, width, height, 900)
  const side = Math.min(width, height) * 0.8
  return readRegion(source, (width - side) / 2, (height - side) / 2, side, side, way === 0 ? 900 : 480)
}

/** Cắt vùng (sx, sy, sw, sh) của nguồn ảnh, thu nhỏ để cạnh dài ≤ maxSide, rồi đọc QR. */
function readRegion(
  source: CanvasImageSource,
  sx: number,
  sy: number,
  sw: number,
  sh: number,
  maxSide: number,
): string | null {
  const scale = Math.min(1, maxSide / Math.max(sw, sh))
  const w = Math.max(1, Math.round(sw * scale))
  const h = Math.max(1, Math.round(sh * scale))
  const canvas = document.createElement('canvas')
  canvas.width = w
  canvas.height = h
  const ctx = canvas.getContext('2d', { willReadFrequently: true })
  if (!ctx) return null
  ctx.drawImage(source, sx, sy, sw, sh, 0, 0, w, h)
  const img = ctx.getImageData(0, 0, w, h)
  // vé luôn là ô đen trên giấy trắng: không thử đảo màu, đọc nhanh gấp đôi
  return jsQR(img.data, w, h, { inversionAttempts: 'dontInvert' })?.data ?? null
}

type Detector = { detect(image: ImageBitmap | HTMLVideoElement): Promise<{ rawValue: string }[]> }

/** Bộ đọc mã có sẵn của điện thoại (Android Chrome); iPhone không có → null. */
export function nativeDetector(): Detector | null {
  const BD = (window as unknown as { BarcodeDetector?: new (o: { formats: string[] }) => Detector })
    .BarcodeDetector
  try {
    return BD ? new BD({ formats: ['qr_code'] }) : null
  } catch {
    return null
  }
}

/** Quá thời gian này thì thôi, báo chụp lại (điện thoại yếu không phải chờ mãi). */
const BUDGET_MS = 10000

const pause = () => new Promise<void>((r) => setTimeout(r, 0))

/**
 * Đọc mã QR trong ẢNH CHỤP (ảnh thư viện). Ảnh chụp khác khung camera: ảnh lớn, mã QR chỉ chiếm một góc nhỏ,
 * hay nghiêng, chói. Thử lần lượt: bộ đọc có sẵn của điện thoại → ảnh nguyên ở nhiều cỡ → cắt từng vùng.
 */
export async function decodePhoto(
  bmp: ImageBitmap,
  accept: (text: string) => boolean,
): Promise<string | null> {
  const native = nativeDetector()
  if (native) {
    try {
      const found = await native.detect(bmp)
      for (const f of found) if (accept(f.rawValue)) return f.rawValue
    } catch {
      // máy không hỗ trợ: đọc bằng cách khác bên dưới
    }
  }
  const { width: w, height: h } = bmp
  const t0 = performance.now()
  const timeLeft = () => performance.now() - t0 < BUDGET_MS
  for (const side of [1600, 1100, 700]) {
    const t = readRegion(bmp, 0, 0, w, h, side)
    if (t && accept(t)) return t
    await pause()
    if (!timeLeft()) return null
  }
  // Cắt 3×3 vùng chồng lên nhau (mỗi vùng 55% khung): mã nhỏ ở góc được phóng to hơn
  const cw = w * 0.55
  const ch = h * 0.55
  for (const fy of [0, 0.225, 0.45]) {
    for (const fx of [0, 0.225, 0.45]) {
      const t = readRegion(bmp, w * fx, h * fy, cw, ch, 1100)
      if (t && accept(t)) return t
      await pause()
      if (!timeLeft()) return null
    }
  }
  return null
}
