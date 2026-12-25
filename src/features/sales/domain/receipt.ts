export type Bank = { bankCode: string; bankAcc: string; bankName: string }

export type InvoiceNo = {
  template: string
  series: string
  no: string
  lookupCode: string
  vat: number | null
}

/** Vé bù giờ (0124): mức tính, cách khách trả, người thu và hóa đơn riêng của khoản bù giờ. */
export type OvertimeSlip = {
  label: string
  billedMin: number
  method: string
  /** null = chưa thu tiền */
  receivedAt: string | null
  cashier: string
  invoice?: InvoiceNo | undefined
}

export type ReceiptOrder = {
  code: string
  createdAt: string
  endedAt: string | null
  routeName: string
  /** Số phút của gói (rỗng với gói không tính theo phút). */
  durationMin?: number | null | undefined
  customerName: string
  phone: string
  guests: number
  vehicles: number
  vehicleCodes: string
  amount: number
  overtimeMin: number
  overtimeAmount: number
  paymentMethod: string
  paid: boolean
  driverCodes: string
  cashier: string
  invoice: {
    company: string
    tax: string
    address: string
    phone: string
    /** Số hóa đơn Viettel (rỗng nếu chưa xuất được). Cả đoàn cùng một số. */
    no?: string
    series?: string
    lookupCode?: string
  } | null
  /** Số hóa đơn Viettel của vé (mọi vé, kể cả khách lẻ). Không có = vé in không số, kế toán gửi lại sau. */
  ticketInvoice?: InvoiceNo | undefined
  slip?: OvertimeSlip | undefined
  /** Mã QR dẫn tới trang công khai xem giờ đón/trả và bù giờ (không có tên, SĐT). */
  track?: { size: number; d: string } | undefined
  /** Số khiếu nại in ở chân vé, đọc từ cài đặt — không viết cứng trong code. */
  complaintPhone?: string | undefined
}

export type ReceiptMode = 've' | 'bugio'

/**
 * Chủ chốt 18/12/2026: vé đang IN THỬ — bỏ hết thông tin, chỉ còn số phút của gói, mã QR và dòng
 * "mẫu thử nghiệm, không có giá trị". Muốn trả vé về bình thường: đổi thành `false`.
 */
/** Mẫu số hóa đơn in trên vé: chỉ số đầu ("5/001" → "5"), giống Viettel và hóa đơn kế toán xuất tay (chủ chốt 21/12/2026). */
export function templateNo(template: string): string {
  return template.split('/')[0]?.trim() ?? ''
}

export const TICKET_TEST_MODE = false

export const COMPANY = {
  name: 'CÔNG TY CỔ PHẦN ĐẦU TƯ THƯƠNG MẠI HOÀNG THÀNH',
  brand: 'XE ĐIỆN HOÀNG THÀNH HUẾ',
  mst: '3301463399',
  addr: '19/14 Trần Văn Kỷ, Phường Phú Xuân, Thành phố Huế, Việt Nam',
  phone: '0905811101',
}

/** Cách trả của đơn khách dọc đường — đúng chữ máy chủ ghi (`driver_road_order`). */
export const ROAD_PAY = 'Tiền mặt (lái xe thu)'

/** Đơn khách dọc đường: lái xe thu tiền mặt, về nộp quầy. Nhận cả chữ cũ để đơn trước đây vẫn đúng. */
export function isRoadPay(paymentMethod: string): boolean {
  return paymentMethod === ROAD_PAY || paymentMethod === 'Khách dọc đường'
}

/** Đọc số tiền bằng chữ (giống `vndInWords` của legacy). */
export function vndInWords(input: number): string {
  let n = Math.round(Number(input) || 0)
  if (n === 0) return 'Không đồng'
  if (n < 0) {
    const abs = vndInWords(-n)
    return `Âm ${abs.charAt(0).toLowerCase()}${abs.slice(1)}`
  }
  const d = ['không', 'một', 'hai', 'ba', 'bốn', 'năm', 'sáu', 'bảy', 'tám', 'chín']
  const read3 = (x: number, full: boolean) => {
    const h = Math.floor(x / 100)
    const t = Math.floor((x % 100) / 10)
    const u = x % 10
    const out: string[] = []
    if (full || h) out.push(`${d[h]} trăm`)
    if (t > 1) out.push(`${d[t]} mươi`)
    else if (t === 1) out.push('mười')
    else if (u && (full || h)) out.push('linh')
    if (u) out.push(u === 1 && t > 1 ? 'mốt' : u === 5 && t ? 'lăm' : u === 4 && t > 1 ? 'tư' : (d[u] ?? ''))
    return out.join(' ')
  }
  const units = ['', ' nghìn', ' triệu', ' tỷ']
  const groups: number[] = []
  while (n > 0) {
    groups.push(n % 1000)
    n = Math.floor(n / 1000)
  }
  const parts: string[] = []
  for (let i = groups.length - 1; i >= 0; i--) {
    const g = groups[i] ?? 0
    if (g === 0) continue
    parts.push(read3(g, i < groups.length - 1) + (units[i] ?? ''))
  }
  const s = `${parts.join(' ')} đồng`
  return s.charAt(0).toUpperCase() + s.slice(1)
}

/** QR VietQR (M03). Trả '' nếu chưa cài tài khoản. */
export function vietQrUrl(bank: Bank | null, amount: number, ref: string): string {
  if (!bank?.bankCode || !bank.bankAcc) return ''
  const q = new URLSearchParams({ amount: String(amount), addInfo: ref, accountName: bank.bankName })
  return `https://img.vietqr.io/image/${encodeURIComponent(bank.bankCode)}-${encodeURIComponent(bank.bankAcc)}-compact2.png?${q}`
}

export function receiptView(o: ReceiptOrder, mode: ReceiptMode, bank: Bank | null) {
  const cars = o.vehicles || 1
  const ot = o.overtimeAmount
  const base = o.amount - ot
  const total = mode === 'bugio' ? ot : base
  const ref = mode === 'bugio' ? `${o.code} tien bu gio` : o.code
  const method = (mode === 'bugio' && o.slip?.method) || o.paymentMethod
  const paid = mode === 'bugio' ? Boolean(o.slip?.receivedAt) : o.paid
  const isTransfer = /chuyển|ví/i.test(method)
  const isRoad = isRoadPay(o.paymentMethod)
  // Vé chuyển khoản chỉ in SAU khi đã nhận tiền → không cần QR; QR chỉ còn cho khoản chưa thu.
  const qr = isTransfer && total > 0 && !paid ? vietQrUrl(bank, total, ref) : ''
  return {
    mode,
    ref,
    total,
    base,
    ot,
    cars,
    unit: Math.round((mode === 'bugio' ? ot : base) / cars),
    method,
    paid,
    /** Hóa đơn của đúng khoản đang in */
    invoiceNo: mode === 'bugio' ? o.slip?.invoice : o.ticketInvoice,
    qr,
    isTransfer,
    isRoad,
    no: o.code,
    title: mode === 'bugio' ? 'VÉ BÙ GIỜ' : 'VÉ XE ĐIỆN',
    sub: mode === 'bugio' ? '' : 'Kiêm phiếu thu · Trình vé khi lên xe',
    when: mode === 'bugio' ? (o.slip?.receivedAt ?? o.endedAt ?? o.createdAt) : o.createdAt,
    // Cảnh báo "chưa cài tài khoản" chỉ khi thật sự cần quét QR (lỗi legacy #17: vé CK đã thu không in dòng này).
    needBankSetup: isTransfer && !qr && total > 0 && !paid,
  }
}

export function receiptText(
  o: ReceiptOrder,
  mode: ReceiptMode,
  bank: Bank | null,
  when: string,
  fmt: (n: number) => string,
): string {
  const v = receiptView(o, mode, bank)
  return [
    `${mode === 'bugio' ? '⏱️' : '🎫'} ${v.title} ${v.no} – ${COMPANY.brand}`,
    `Thời gian: ${when}`,
    `Khách: ${o.customerName || 'Khách lẻ'}`,
    `Tuyến: ${o.routeName}`,
    v.invoiceNo
      ? `Hóa đơn: mẫu ${templateNo(v.invoiceNo.template)}, ký hiệu ${v.invoiceNo.series}, số ${v.invoiceNo.no}`
      : '',
    mode === 'bugio'
      ? `${o.slip?.label ?? 'Phí phụ trội thời gian sử dụng xe điện'} (trễ ${o.overtimeMin} phút): ${fmt(v.ot)}`
      : `Tiền xe: ${v.cars} xe × ${fmt(v.unit)} = ${fmt(v.base)}`,
    `${mode === 'bugio' ? 'THU THÊM' : 'TỔNG CỘNG'}: ${fmt(v.total)} (${vndInWords(v.total)})`,
    `Hình thức: ${v.method}`,
    v.isTransfer && !(mode === 'bugio' && v.paid) && bank?.bankAcc
      ? `Chuyển khoản: ${bank.bankCode} ${bank.bankAcc} – ${bank.bankName} – ND: ${v.ref}`
      : '',
    `Cảm ơn Quý khách! Hotline ${COMPANY.phone}`,
    v.invoiceNo
      ? `Tra cứu hóa đơn: https://vinvoice.viettel.vn/utilities/invoice-search${v.invoiceNo.lookupCode ? ` · Mã số bí mật: ${v.invoiceNo.lookupCode}` : ''}`
      : '',
  ]
    .filter(Boolean)
    .join('\n')
}
