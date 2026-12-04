import QRCode from 'qrcode'

export type QrPath = { size: number; d: string }

/** Mã QR tạo cục bộ (không gọi dịch vụ ngoài): trả đường vẽ SVG, mỗi ô đen là một hình vuông 1×1. */
export function qrPath(text: string): QrPath {
  const qr = QRCode.create(text, { errorCorrectionLevel: 'M' })
  const size = qr.modules.size
  const data = qr.modules.data
  let d = ''
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      if (data[y * size + x]) d += `M${x} ${y}h1v1h-1z`
    }
  }
  return { size, d }
}
