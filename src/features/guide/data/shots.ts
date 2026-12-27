import type { GuideShot } from '../types'

/**
 * Ảnh chụp màn hình thật (tài khoản TEST, dữ liệu thử) trong public/huong-dan. Khung đỏ + số trên ảnh
 * khớp số thứ tự các dòng hướng dẫn đi kèm. Chụp lại khi giao diện đổi (10/12/2026).
 */
const s = (file: string, alt: string, width: number, height: number): GuideShot => ({
  src: `/huong-dan/${file}.jpg`,
  alt,
  width,
  height,
})

export const SHOTS = {
  qvChonGoi: s('qv-chon-goi', 'Bán nhanh: quầy, số khách, gói, khách CTV', 596, 984),
  qvThongTin: s('qv-thong-tin', 'Bán nhanh: SĐT khách, thông tin thêm, hóa đơn', 628, 509),
  qvThuTien: s('qv-thu-tien', 'Bán nhanh: chọn cách trả rồi bấm BÁN', 628, 337),
  qvChuyenKhoan: s('qv-chuyen-khoan', 'Bán chuyển khoản: thấy tiền về mới xuất vé', 452, 676),
  qvInVe: s('qv-in-ve', 'Vé in: SĐT khách và mã QR ở cuối vé', 840, 1340),
  dxMotXeMotVe: s('dx-mot-xe-mot-ve', 'Đoàn 10 khách: máy tự chia 2 xe, 2 vé', 628, 796),
  dxChoXe: s('dx-cho-xe', 'Điều xe: khách đang chờ, vé của đoàn có nhãn Xe 1/2', 689, 560),
  dxDangChay: s('dx-dang-chay', 'Điều xe: chuyến đang chạy và nút Hoàn tất', 689, 231),
  dxKhongQuet: s('dx-khong-quet', 'Cho xe chạy khi lái xe không quét được vé', 655, 436),
  dxBangTin: s('dx-bang-tin', 'Bảng tin chuyến hôm nay', 1002, 338),
  lxDiemDanhNut: s('lx-diem-danh-nut', 'Nút Điểm danh ở đầu màn hình', 780, 402),
  lxDiemDanh: s('lx-diem-danh', 'Hộp Điểm danh: Vào ca / Ra ca', 780, 563),
  lxNhanXe: s('lx-nhan-xe', 'Nhận xe: điểm danh rồi chọn xe', 752, 1104),
  lxChoChuyen: s('lx-cho-chuyen', 'Lái xe: nút quét QR và khách đang chờ', 780, 1068),
  lxNghiTanCa: s('lx-nghi-tan-ca', 'Nút Tạm nghỉ và Tan ca', 780, 224),
  lxQuetQr: s('lx-quet-qr', 'Quét QR: đưa mã trên vé vào khung', 780, 1688),
  lxTrenDuong: s('lx-tren-duong', 'Đang chạy: xem SĐT khách, đồng hồ đếm ngược', 780, 1000),
  lxDangChay: s('lx-dang-chay', 'Trả khách: chọn điểm trả rồi bấm CHỤP ẢNH ĐỂ TRẢ KHÁCH', 780, 1076),
  lxChupAnh: s('lx-chup-anh', 'Chụp khách vừa xuống xe', 780, 1688),
  lxGuiAnh: s('lx-gui-anh', 'Xem lại ảnh rồi gửi', 780, 1688),
  lxDocDuong: s('lx-doc-duong', 'Khách dọc đường: tạo vé ngay trên điện thoại', 780, 715),
  lxBaoHong: s('lx-bao-hong', 'Báo hỏng xe', 780, 798),
  lxDoiXe: s('lx-doi-xe', 'Đổi xe', 780, 1400),
  bvTraDon: s('bv-tra-don', 'Bán vé: tra đơn', 1002, 472),
  bvInTao: s('bv-in-tao', 'Bán vé: in vé, tạo đơn mới', 1002, 722),
  bvDoiHuy: s('bv-doi-huy', 'Nút Đổi gói và Hủy đơn', 400, 186),
  bvDoiGoi: s('bv-doi-goi', 'Hộp Đổi gói / số khách', 516, 498),
  bvHuy: s('bv-huy', 'Hộp Hủy đơn', 516, 358),
  bvAnh: s('bv-anh', 'Ảnh vé, ảnh trả khách và kho ảnh', 1010, 862),
  ktGiaoDich: s('kt-giao-dich', 'Đối soát: chọn ngày, lọc giao dịch', 1002, 265),
  ktHoanTien: s('kt-hoan-tien', 'Hoàn tiền cho khách', 1002, 168),
  ktChotCa: s('kt-chot-ca', 'Chốt ca: nhập số đã đếm, máy báo khớp / lệch', 516, 645),
  hcDangKy: s('hc-dang-ky', 'Hàng chờ: đăng ký, khách CTV tự hiện tên, dịch vụ, số khách', 356, 668),
  kcBang: s('kc-bang', 'Khách CTV hôm nay: tra khách và nút Đưa vào hàng chờ', 948, 357),
  hcDoan: s('hc-doan', 'Đoàn nhiều xe tách ô, cùng màu: Đoàn A · xe 1/4', 674, 247),
  hcTraThuTu: s('hc-tra-thu-tu', 'Ô Khách hỏi đứng thứ mấy và kết quả', 674, 230),
  hcGoi: s('hc-goi', 'Nút Gọi khách khi có xe', 676, 180),
  hcBanVe: s('hc-ban-ve', 'Nút Bán vé ở dòng chờ', 676, 180),
  hcBoQua: s('hc-bo-qua', 'Nút Bỏ qua và Hủy (có ô lý do)', 676, 180),
  tqBaoCaoQuay: s('tq-bao-cao-quay', 'Tổng quan: tab Báo cáo quầy vé, chọn kỳ, xuất Excel', 992, 441),
  tqNgay: s('tq-ngay', 'Tổng quan ngày và cảnh báo', 1010, 470),
} satisfies Record<string, GuideShot>
