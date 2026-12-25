import { formatLongDateTime, formatTimeDate } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import {
  type Bank,
  COMPANY,
  type ReceiptMode,
  type ReceiptOrder,
  receiptView,
  TICKET_TEST_MODE,
  templateNo,
  vndInWords,
} from '../domain/receipt'

const wrap = { fontFamily: 'Arial,sans-serif', color: '#111', fontSize: 12, lineHeight: 1.4 } as const
const stars = { fontSize: 11, overflow: 'hidden', whiteSpace: 'nowrap' } as const
const dash = { borderTop: '1px dashed #999', margin: '8px 0' } as const

function Row({ a, b, bold }: { a: string; b: string; bold?: boolean }) {
  return (
    <tr>
      <td style={{ padding: '2px 0', color: '#555' }}>{a}</td>
      <td style={{ padding: '2px 0', textAlign: 'right', fontWeight: bold ? 700 : undefined }}>{b}</td>
    </tr>
  )
}

/** Bố cục, cỡ chữ, thứ tự dòng y hệt `receiptHtml` của legacy (M03). Tiền lấy từ máy chủ. */
export function ReceiptView({
  order,
  mode,
  bank,
}: {
  order: ReceiptOrder
  mode: ReceiptMode
  bank: Bank | null
}) {
  const x = receiptView(order, mode, bank)
  const longDate = formatLongDateTime(x.when)
  if (TICKET_TEST_MODE && mode === 've') {
    return (
      <div style={wrap}>
        <div
          style={{
            border: '2px dashed #111',
            borderRadius: 8,
            padding: '8px 10px',
            margin: 0,
            textAlign: 'center',
            fontWeight: 700,
            fontSize: 15,
            lineHeight: 1.3,
          }}
        >
          MẪU THỬ NGHIỆM
          <div style={{ fontWeight: 600, fontSize: 12, marginTop: 2 }}>
            Không có giá trị về vé cũng như hóa đơn
          </div>
        </div>
        <div style={{ textAlign: 'center', margin: '14px 0 4px' }}>
          <div style={{ fontWeight: 700, fontSize: 38, lineHeight: 1 }}>
            {order.durationMin ? order.durationMin : order.routeName}
          </div>
          {order.durationMin ? (
            <div style={{ fontWeight: 700, fontSize: 18, letterSpacing: 4, marginTop: 2 }}>PHÚT</div>
          ) : null}
        </div>
        {order.track && (
          <div style={{ textAlign: 'center', marginTop: 8 }}>
            <svg
              viewBox={`-2 -2 ${order.track.size + 4} ${order.track.size + 4}`}
              width={150}
              height={150}
              role="img"
              aria-label="Mã QR của vé"
              shapeRendering="crispEdges"
              style={{ display: 'block', margin: '0 auto' }}
            >
              <rect x={-2} y={-2} width={order.track.size + 4} height={order.track.size + 4} fill="#fff" />
              <path d={order.track.d} fill="#000" />
            </svg>
          </div>
        )}
        <div
          style={{
            background: '#111',
            color: '#fff',
            borderRadius: 8,
            padding: '9px 10px',
            marginTop: 10,
            textAlign: 'center',
            lineHeight: 1.3,
          }}
        >
          <div style={{ fontWeight: 700, fontSize: 16 }}>LÁI XE PHẢI QUÉT VÉ</div>
          <div style={{ fontWeight: 600, fontSize: 13, marginTop: 2 }}>
            khi khách đã lên xe và xe chuẩn bị di chuyển
          </div>
        </div>
      </div>
    )
  }
  return (
    <div style={wrap}>
      {mode === 'bugio' ? (
        <>
          <div style={{ textAlign: 'center' }}>
            <div style={{ fontWeight: 700, fontSize: 13 }}>{COMPANY.brand}</div>
            <div style={{ fontSize: 11 }}>{COMPANY.name}</div>
            <div style={{ fontSize: 11 }}>
              MST: {COMPANY.mst} · ĐT: {COMPANY.phone}
            </div>
            <div style={{ fontSize: 11 }}>{COMPANY.addr}</div>
            <div style={{ fontWeight: 800, fontSize: 16, marginTop: 8, letterSpacing: 1 }}>{x.title}</div>
            {x.sub && <div style={{ fontSize: 10, color: '#555' }}>{x.sub}</div>}
            <div style={{ fontSize: 11 }}>{formatTimeDate(x.when)}</div>
            {order.ticketInvoice && mode !== 'bugio' && (
              <div style={{ fontSize: 11, fontWeight: 700 }}>
                Loại mẫu: {templateNo(order.ticketInvoice.template)} · Ký hiệu: {order.ticketInvoice.series} ·
                Số: {order.ticketInvoice.no}
              </div>
            )}
          </div>
          <div style={dash} />
          <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: 12 }}>
            <tbody>
              <Row a="Khách hàng" b={order.customerName || 'Khách lẻ'} />
              {order.phone && <Row a="Điện thoại" b={order.phone} />}
              <Row a="Mã đơn" b={order.code} />
              <Row a="Tuyến" b={order.routeName} />
              <Row a="Số khách" b={`${order.guests} khách`} />
              <Row a="Xe" b={`${x.cars} xe${order.vehicleCodes ? ` (${order.vehicleCodes})` : ''}`} />
            </tbody>
          </table>
          <div style={dash} />
          <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: 12 }}>
            <tbody>
              {mode === 'bugio' ? (
                <Row
                  a={`Đi quá ${order.overtimeMin || ''} phút so với gói (${x.cars} xe)`}
                  b={formatVnd(x.ot)}
                />
              ) : (
                <Row a={`Tiền xe: ${x.cars} × ${formatVnd(x.unit)}`} b={formatVnd(x.base)} />
              )}
              <tr>
                <td style={{ padding: '6px 0 2px', fontWeight: 800, fontSize: 14 }}>
                  {mode === 'bugio' ? 'THU THÊM' : 'TỔNG CỘNG'}
                </td>
                <td style={{ padding: '6px 0 2px', textAlign: 'right', fontWeight: 800, fontSize: 15 }}>
                  {formatVnd(x.total)}
                </td>
              </tr>
            </tbody>
          </table>
          <div style={{ fontSize: 11, fontStyle: 'italic', color: '#444' }}>
            Bằng chữ: {vndInWords(x.total)}
          </div>
          <div style={{ fontSize: 11, marginTop: 4 }}>
            Hình thức: <b>{order.paymentMethod || '—'}</b>
            {!order.paid && mode !== 'bugio' && !x.isRoad && (
              <b style={{ color: '#b91c1c' }}> · CHƯA THU TIỀN</b>
            )}
          </div>
          {x.isRoad && mode !== 'bugio' && (
            <div style={{ fontSize: 10, color: '#555' }}>
              Khách dọc đường · lái xe {order.driverCodes} thu tiền mặt, nộp lại quầy
            </div>
          )}
        </>
      ) : (
        <div style={{ textAlign: 'center' }}>
          <div style={{ fontWeight: 700, fontSize: 14 }}>
            CÔNG TY CỔ PHẦN ĐẦU TƯ
            <br />
            THƯƠNG MẠI HOÀNG THÀNH
          </div>
          <div style={{ fontSize: 11 }}>
            Địa chỉ: 19/14 Trần Văn Kỷ, Phường Phú Xuân,
            <br />
            Thành phố Huế, Việt Nam
          </div>
          <div style={{ fontSize: 12 }}>
            <b>MST: {COMPANY.mst}</b>
          </div>
          <div style={{ fontSize: 12 }}>
            <b>SĐT: {COMPANY.phone}</b>
          </div>
          {order.ticketInvoice && (
            <div style={{ fontSize: 11 }}>
              Loại mẫu: {templateNo(order.ticketInvoice.template)} Ký hiệu: {order.ticketInvoice.series} Số:{' '}
              {order.ticketInvoice.no}
            </div>
          )}
          <div style={stars}>{'*'.repeat(48)}</div>
          <div style={{ fontWeight: 800, fontSize: 19, marginTop: 4 }}>VÉ DỊCH VỤ XE ĐIỆN</div>
          <div style={{ fontSize: 17, marginTop: 2 }}>{order.routeName}</div>
          <div style={{ fontSize: 15, marginTop: 2 }}>
            Giá: <b>{formatVnd(x.unit).replace('đ', '')} VND/Lượt</b>
          </div>
          {order.ticketInvoice?.vat != null && (
            <div style={{ fontSize: 12, fontStyle: 'italic' }}>
              (Giá trên đã bao gồm {order.ticketInvoice.vat}% thuế GTGT)
            </div>
          )}
          <div style={{ fontSize: 13, marginTop: 2 }}>{longDate.date}</div>
          <div style={{ fontSize: 13 }}>{longDate.time}</div>
          {!order.invoice && (
            <div style={{ fontSize: 14, marginTop: 4 }}>
              Khách hàng: <b>Khách hàng cá nhân</b>
            </div>
          )}
          {order.phone && (
            <div style={{ fontSize: 14, marginTop: 4 }}>
              SĐT khách: <b>{order.phone}</b>
            </div>
          )}
          <div style={stars}>{'*'.repeat(48)}</div>
        </div>
      )}
      {order.invoice && mode !== 'bugio' && (
        <div style={{ fontSize: 11, marginTop: 4, padding: 4, border: '1px solid #999' }}>
          Xuất HĐĐT cho: <b>{order.invoice.company}</b>
          <br />
          MST: {order.invoice.tax} · {order.invoice.address}
          {order.invoice.no ? (
            <>
              <br />
              <b>
                Hóa đơn số {order.invoice.no}
                {order.invoice.series ? ` · ký hiệu ${order.invoice.series}` : ''}
              </b>
              {order.invoice.lookupCode && (
                <>
                  <br />
                  Mã tra cứu: {order.invoice.lookupCode}
                </>
              )}
              <br />
              Tra cứu: vinvoice.viettel.vn/utilities/invoice-search
            </>
          ) : (
            <>
              <br />
              <i>Hóa đơn chưa có số, kế toán sẽ xuất sau</i>
            </>
          )}
          {order.invoice.phone && (
            <>
              <br />
              ĐT: {order.invoice.phone}
            </>
          )}
        </div>
      )}
      {mode === 'bugio' && (
        <div style={{ fontSize: 10, color: '#555', marginTop: 2 }}>
          Vé gốc {order.code}: {formatVnd(x.base)} (đã thu trước khi lên xe)
        </div>
      )}
      {x.qr ? (
        <div style={{ textAlign: 'center', marginTop: 8 }}>
          {/* biome-ignore lint/performance/noImgElement: ảnh QR VietQR bên ngoài, in 80mm */}
          <img src={x.qr} alt="QR chuyển khoản" style={{ width: 170, height: 'auto' }} />
          <div style={{ fontSize: 10, color: '#555' }}>Quét mã để chuyển khoản · Nội dung: {x.ref}</div>
        </div>
      ) : (
        x.needBankSetup && (
          <div style={{ marginTop: 6, fontSize: 10, color: '#b45309' }}>
            Chưa cài tài khoản nhận chuyển khoản (mục Cài đặt → Tài khoản ngân hàng)
          </div>
        )
      )}
      {mode === 'bugio' && (
        <div style={{ fontSize: 10, color: '#555', marginTop: 6 }}>
          Phiếu thu không thay thế hóa đơn GTGT. Quý khách cần hóa đơn công ty vui lòng báo nhân viên.
        </div>
      )}
      {mode === 'bugio' && (
        <>
          <div style={{ fontSize: 11, marginTop: 4 }}>Nhân viên thu: {order.cashier}</div>
          <div style={{ fontSize: 10, color: '#555', marginTop: 4 }}>
            Chỉ thu thêm đúng số tiền bù giờ hiện ra khi quét mã trên vé.
            {order.complaintPhone ? ` Khiếu nại: ${order.complaintPhone}` : ''}
          </div>
        </>
      )}
      {mode === 'bugio' && (
        <div style={{ textAlign: 'center', fontWeight: 700, marginTop: 6 }}>
          Cảm ơn Quý khách! Hẹn gặp lại 🌸
        </div>
      )}
      {order.ticketInvoice && mode !== 'bugio' && (
        <div style={{ fontSize: 10, marginTop: 8, textAlign: 'center' }}>
          <div style={{ textAlign: 'left', color: '#555' }}>
            Vé đã xuất hoá đơn điện tử, quý khách cần hoá đơn giá trị gia tăng. Vui lòng truy cập vào link tra
            cứu và mã số bí mật ở bên dưới.
          </div>
          <div style={{ textAlign: 'left', marginTop: 4 }}>
            Đơn vị cung cấp: Viettel (MST: 0100109106)
            <br />
            Link tra cứu: https://vinvoice.viettel.vn/utilities/invoice-search
            {order.ticketInvoice.lookupCode && (
              <>
                <br />
                Mã bí mật: <b>{order.ticketInvoice.lookupCode}</b>
              </>
            )}
          </div>
        </div>
      )}
      {mode !== 'bugio' && (
        <div style={{ textAlign: 'center', fontWeight: 700, marginTop: 8 }}>
          Cảm ơn Quý khách! Hẹn gặp lại 🌸
        </div>
      )}
      {order.track && (
        <div style={{ textAlign: 'center', marginTop: 8 }}>
          <svg
            viewBox={`-2 -2 ${order.track.size + 4} ${order.track.size + 4}`}
            width={96}
            height={96}
            role="img"
            aria-label="Mã QR xem giờ đón, giờ trả và tiền bù giờ"
            shapeRendering="crispEdges"
            style={{ display: 'block', margin: '0 auto' }}
          >
            <rect x={-2} y={-2} width={order.track.size + 4} height={order.track.size + 4} fill="#fff" />
            <path d={order.track.d} fill="#000" />
          </svg>
          <div style={{ fontSize: 10, color: '#555' }}>
            Quét mã xem giờ đón, giờ trả và số phút đi quá giờ (nếu có)
          </div>
        </div>
      )}
    </div>
  )
}
