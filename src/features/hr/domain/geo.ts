/** Mã lỗi định vị của trình duyệt (GeolocationPositionError.code). */
export const GEO_DENIED = 1
export const GEO_UNAVAILABLE = 2
export const GEO_TIMEOUT = 3

/** Trình duyệt nhúng trong Zalo / Facebook / Messenger… thường không cho lấy vị trí. */
export function isInAppBrowser(userAgent: string): boolean {
  return /Zalo|FBAN|FBAV|FB_IAB|Messenger|Instagram|Line\//i.test(userAgent)
}

/** Câu báo lỗi định vị bằng tiếng Việt, nói rõ nguyên nhân và cách xử lý. */
export function geoErrorMessage(code: number, inApp: boolean): string {
  if (inApp)
    return 'Anh/chị đang mở trong Zalo/Facebook nên không lấy được vị trí. Bấm dấu ⋯ rồi chọn "Mở bằng Chrome" (iPhone: Safari), sau đó bấm Đo lại.'
  if (code === GEO_DENIED)
    return 'Trang đang bị chặn lấy vị trí. Bật Vị trí (GPS) trong cài đặt điện thoại, bấm ổ khóa cạnh địa chỉ trang, chọn Vị trí → Cho phép, rồi bấm lại.'
  if (code === GEO_TIMEOUT)
    return 'GPS bắt tín hiệu quá lâu. Ra chỗ thoáng (gần cửa sổ, ngoài trời) rồi bấm lại.'
  return 'Điện thoại chưa có tín hiệu vị trí. Bật Vị trí (GPS) trong cài đặt, ra chỗ thoáng rồi bấm lại.'
}
