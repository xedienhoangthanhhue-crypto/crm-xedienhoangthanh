/** Lề trắng quanh ảnh (px) để chữ không sát mép khi gửi khách. */
const PAD = 14

/**
 * Chụp một khối trên trang thành ảnh PNG nét gấp `scale` lần, làm ngay trong trình duyệt, không gửi đi đâu.
 * Chỉ dùng cho khối viết style ngay tại chỗ (như tờ vé): style từ file CSS và ảnh ngoài không theo vào ảnh chụp.
 */
export async function elementToPng(el: HTMLElement, scale = 3): Promise<Blob> {
  const w = Math.ceil(el.offsetWidth)
  const h = Math.ceil(el.offsetHeight)
  const W = w + PAD * 2
  const H = h + PAD * 2
  const html = new XMLSerializer().serializeToString(el)
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="${W * scale}" height="${H * scale}" viewBox="0 0 ${W} ${H}">` +
    `<foreignObject x="${PAD}" y="${PAD}" width="${w}" height="${h + PAD}">${html}</foreignObject></svg>`
  const img = new Image()
  img.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`
  await img.decode()
  const canvas = document.createElement('canvas')
  canvas.width = W * scale
  canvas.height = H * scale
  const ctx = canvas.getContext('2d')
  if (!ctx) throw new Error('Trình duyệt không vẽ được ảnh')
  ctx.fillStyle = '#fff'
  ctx.fillRect(0, 0, canvas.width, canvas.height)
  ctx.drawImage(img, 0, 0, canvas.width, canvas.height)
  return new Promise((resolve, reject) =>
    canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('Không tạo được ảnh'))), 'image/png'),
  )
}
