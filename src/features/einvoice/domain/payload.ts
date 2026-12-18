// Thuần: không import next / react / @supabase (AGENTS 3).
export type InvoiceLine = {
  orderCode: string
  routeName: string
  ticket: number
  overtime: number
  method: string
}
export type InvoiceInput = {
  uuid: string
  vat: number
  templateCode: string
  series: string
  invoiceType: string
  seller: { taxCode: string; name: string; address: string }
  buyer: { retail?: boolean; company: string; taxCode: string; address: string; email: string | null }
  lines: InvoiceLine[]
}

/** Giá đã gồm thuế: tách ngược theo từng dòng để tổng hóa đơn bằng ĐÚNG tiền đã thu. */
export function splitGross(gross: number, vat: number): { net: number; tax: number } {
  const net = Math.round((gross * 100) / (100 + vat))
  return { net, tax: gross - net }
}

function paymentOf(methods: string[]) {
  const cash = methods.some((m) => m.startsWith('Tiền mặt'))
  const transfer = methods.some((m) => m.startsWith('Chuyển khoản'))
  if (cash && transfer) return { paymentMethod: '3', paymentMethodName: 'TM/CK' }
  if (transfer) return { paymentMethod: '2', paymentMethodName: 'CK' }
  return { paymentMethod: '1', paymentMethodName: 'TM' }
}

export function buildInvoice(i: InvoiceInput) {
  const rows = i.lines.flatMap((l) => [
    { name: `Vé xe điện ${l.routeName} – mã ${l.orderCode}`, gross: l.ticket },
    ...(l.overtime > 0 ? [{ name: `Phí bù giờ – mã ${l.orderCode}`, gross: l.overtime }] : []),
  ])
  const items = rows.map((r, k) => {
    const { net, tax } = splitGross(r.gross, i.vat)
    return {
      lineNumber: k + 1,
      selection: 1,
      itemName: r.name,
      unitName: 'Lượt',
      quantity: 1,
      unitPrice: net,
      itemTotalAmountWithoutTax: net,
      taxPercentage: i.vat,
      taxAmount: tax,
    }
  })
  const before = items.reduce((s, x) => s + x.itemTotalAmountWithoutTax, 0)
  const tax = items.reduce((s, x) => s + x.taxAmount, 0)
  const total = before + tax

  const payload = {
    generalInvoiceInfo: {
      invoiceType: i.invoiceType,
      templateCode: i.templateCode,
      invoiceSeries: i.series,
      currencyCode: 'VND',
      adjustmentType: '1',
      paymentStatus: true,
      cusGetInvoiceRight: true,
      transactionUuid: i.uuid,
      // KHÔNG gửi invoiceIssuedDate: để SInvoice lấy giờ hiện tại, tránh lỗi trình tự ngày lập
    },
    sellerInfo: {
      sellerLegalName: i.seller.name,
      sellerTaxCode: i.seller.taxCode,
      sellerAddressLine: i.seller.address,
    },
    buyerInfo: {
      // Khách lẻ: tên "Bán hàng cho người tiêu dùng", không mã số thuế, đánh dấu "người mua không lấy hóa đơn" (vé bán lẻ)
      buyerName: i.buyer.retail ? 'Bán hàng cho người tiêu dùng' : '',
      buyerLegalName: i.buyer.retail ? '' : i.buyer.company,
      buyerTaxCode: i.buyer.retail ? '' : i.buyer.taxCode,
      buyerAddressLine: i.buyer.address,
      buyerEmail: i.buyer.email ?? '',
      buyerNotGetInvoice: i.buyer.retail ? 1 : 0,
    },
    payments: [paymentOf(i.lines.map((l) => l.method))],
    itemInfo: items,
    taxBreakdowns: [{ taxPercentage: i.vat, taxableAmount: before, taxAmount: tax }],
    summarizeInfo: {
      totalAmountWithoutTax: before,
      totalTaxAmount: tax,
      totalAmountWithTax: total,
      discountAmount: 0,
    },
  }
  return { payload, before, tax, total }
}
