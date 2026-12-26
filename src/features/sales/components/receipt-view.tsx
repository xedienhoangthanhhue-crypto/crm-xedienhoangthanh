import { formatLongDateTime } from '@/shared/lib/format-datetime'
import { formatVnd } from '@/shared/lib/format-vnd'
import {
  type Bank,
  COMPANY,
  type ReceiptMode,
  type ReceiptOrder,
  receiptView,
  TICKET_TEST_MODE,
  templateNo,
} from '../domain/receipt'

const wrap = { fontFamily: 'Arial,sans-serif', color: '#111', fontSize: 12, lineHeight: 1.4 } as const
/** Lề trắng quanh mã QR (số ô), đúng chuẩn để máy quét tách được mã khỏi chữ xung quanh. */
const QR_QUIET = 4
const stars = { fontSize: 11, overflow: 'hidden', whiteSpace: 'nowrap' } as const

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
  const isOt = mode === 'bugio'
  const inv = x.invoiceNo
  const slipName = order.slip?.label ?? 'Phí phụ trội thời gian sử dụng xe điện'
  const customer = (
    <>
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
    </>
  )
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
        {inv && (
          <div style={{ fontSize: 11 }}>
            Loại mẫu: {templateNo(inv.template)} Ký hiệu: {inv.series} Số: {inv.no}
          </div>
        )}
        <div style={stars}>{'*'.repeat(48)}</div>
        {/* Giữ 700: mức 800 là Arial Black, phông này thiếu chữ tiếng Việt (Ị, Ụ, Ệ, Ờ) nên in ra lệch kiểu */}
        <div style={{ fontWeight: 700, fontSize: 22, marginTop: 4 }}>VÉ DỊCH VỤ XE ĐIỆN</div>
        <div style={{ fontSize: 17, marginTop: 2 }}>{isOt ? slipName : order.routeName}</div>
        <div style={{ fontSize: 15, marginTop: 2 }}>
          Giá: <b>{formatVnd(x.unit).replace('đ', '')}</b>
          {isOt ? ' VNĐ/Lượt' : <b> VND/Lượt</b>}
        </div>
        {isOt && x.cars > 1 && (
          <div style={{ fontSize: 15 }}>
            {x.cars} xe: <b>{formatVnd(x.total)}</b>
          </div>
        )}
        {inv?.vat != null && (
          <div style={{ fontSize: 12, fontStyle: 'italic' }}>(Giá trên đã bao gồm {inv.vat}% thuế GTGT)</div>
        )}
        <div style={{ fontSize: 13, marginTop: 2 }}>{longDate.date}</div>
        <div style={{ fontSize: 13 }}>{longDate.time}</div>
        {!isOt && customer}
        <div style={stars}>{'*'.repeat(48)}</div>
      </div>
      {order.invoice && (
        <div style={{ fontSize: 11, marginTop: 4, padding: 4, border: '1px solid #999' }}>
          Xuất HĐĐT cho: <b>{order.invoice.company}</b>
          <br />
          MST: {order.invoice.tax} · {order.invoice.address}
          {inv ? (
            <>
              <br />
              <b>
                Hóa đơn số {inv.no}
                {inv.series ? ` · ký hiệu ${inv.series}` : ''}
              </b>
              {inv.lookupCode && (
                <>
                  <br />
                  Mã tra cứu: {inv.lookupCode}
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
      {inv && (
        <div style={{ fontSize: 10, marginTop: 8, textAlign: 'center' }}>
          {!isOt && (
            <div style={{ textAlign: 'left', color: '#555' }}>
              Vé đã xuất hoá đơn điện tử, quý khách cần hoá đơn giá trị gia tăng. Vui lòng truy cập vào link
              tra cứu và mã số bí mật ở bên dưới.
            </div>
          )}
          <div style={{ textAlign: 'left', marginTop: 4 }}>
            Đơn vị cung cấp: Viettel (MST: 0100109106)
            <br />
            Link tra cứu: https://vinvoice.viettel.vn/utilities/invoice-search
            {inv.lookupCode && (
              <>
                <br />
                Mã bí mật: <b>{inv.lookupCode}</b>
              </>
            )}
          </div>
        </div>
      )}
      {/* Vé bù giờ: mọi dòng phía trên giống phiếu máy POS / Viettel (đối chiếu tờ 32611); thông tin riêng của CRM ở đây */}
      {isOt && (
        <div
          style={{
            fontSize: 13,
            marginTop: 8,
            paddingTop: 6,
            borderTop: '1px dashed #111',
            textAlign: 'center',
          }}
        >
          <div style={{ fontSize: 14 }}>
            Khách trễ: <b>{order.overtimeMin} phút</b>
          </div>
          <div>
            Vé gốc {order.code}
            {order.vehicleCodes ? ` · xe ${order.vehicleCodes}` : ''}
          </div>
          <div>{x.paid ? `Đã thu: ${x.method}` : <b style={{ color: '#b91c1c' }}>CHƯA THU TIỀN</b>}</div>
          {customer}
        </div>
      )}
      {isOt && (
        <div style={{ fontSize: 11, marginTop: 6, textAlign: 'center' }}>
          <b>Vé này chỉ để thu tiền bù giờ, không dùng để lên xe.</b>
          {order.slip?.cashier ? <div>Nhân viên thu: {order.slip.cashier}</div> : null}
          {order.complaintPhone ? <div>Khiếu nại: {order.complaintPhone}</div> : null}
        </div>
      )}
      <div style={{ textAlign: 'center', fontWeight: 700, marginTop: 8 }}>
        Cảm ơn Quý khách! Hẹn gặp lại 🌸
      </div>
      {order.track && !isOt && (
        <div style={{ textAlign: 'center', marginTop: 8 }}>
          {/* Mỗi ô đúng 1mm = 8 chấm của máy in nhiệt 203dpi: nét, không lem, lái xe quét nhanh (chủ chốt 25/12/2026) */}
          <svg
            viewBox={`${-QR_QUIET} ${-QR_QUIET} ${order.track.size + QR_QUIET * 2} ${order.track.size + QR_QUIET * 2}`}
            width={`${order.track.size + QR_QUIET * 2}mm`}
            height={`${order.track.size + QR_QUIET * 2}mm`}
            role="img"
            aria-label="Mã QR xem giờ đón, giờ trả và tiền bù giờ"
            shapeRendering="crispEdges"
            style={{ display: 'block', margin: '0 auto' }}
          >
            <rect
              x={-QR_QUIET}
              y={-QR_QUIET}
              width={order.track.size + QR_QUIET * 2}
              height={order.track.size + QR_QUIET * 2}
              fill="#fff"
            />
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
