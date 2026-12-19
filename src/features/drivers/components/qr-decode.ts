import jsQR from 'jsqr'

/** Đọc mã từ một khung (video đang quay): một lần, thu nhỏ vừa phải cho nhanh. */
export function decodeFrame(source: CanvasImageSource, width: number, height: number): string | null {
  if (!width || !height) return null
  return readRegion(source, 0, 0, width, height, 900)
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
  return jsQR(img.data, w, h)?.data ?? null
}

type Detector = { detect(image: ImageBitmap): Promise<{ rawValue: string }[]> }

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
  const BD = (window as unknown as { BarcodeDetector?: new (o: { formats: string[] }) => Detector })
    .BarcodeDetector
  if (BD) {
    try {
      const found = await new BD({ formats: ['qr_code'] }).detect(bmp)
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
