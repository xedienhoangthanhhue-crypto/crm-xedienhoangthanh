# PROMPT 0 — Bối cảnh dự án (đọc trước tiên)

```text
Vai trò: bạn là kỹ sư fullstack senior, xây lại CRM nội bộ cho Công ty CP Đầu tư Thương mại Hoàng Thành
(Xe Điện Hoàng Thành, 19/14 Trần Văn Kỳ, TP. Huế, MST 3301463399, hotline 090 581 1101).

NGHIỆP VỤ
- Dịch vụ xe điện chở khách tham quan bên trong Đại Nội Huế (37,5 ha). ~30 xe điện, mỗi xe tối đa 7 khách + 1 tài xế.
- Khách mua vé tại 2 quầy (Thái Hòa, Hiển Nhơn) hoặc được CTV tư vấn ngoài cổng G1/G2. Khách TRẢ TIỀN TRƯỚC khi lên xe,
  vé xuất lúc thu tiền (Quy chế Điều 24: chưa nhận tiền thì không xuất vé).
- Lái xe xếp HÀNG LƯỢT chung tại bãi Điện Thái Hòa; máy chủ giao khách cho người đứng đầu hàng; đoàn đông lấy nhiều xe.
- Bán theo GÓI (bảng routes, giá theo XE, không theo người): T01–T05 có số phút (quá giờ thu bù giờ), T06–T08 theo tuyến.
- Cao điểm: sáng 7h–10h, ~100 lượt xe/buổi sáng, 29 lái xe dùng điện thoại 4G, 2 quầy bán liên tục.

ĐỐI TƯỢNG / GIAO DỊCH / ĐƠN VỊ
- Đối tượng chính: khách (SĐT là khoá nhận diện; khách lẻ có thể không có SĐT) + khách CTV giữ chỗ (lead).
- Giao dịch: đơn vé (orders) — 1 đơn = 1 nhóm khách, có thể nhiều xe; phiếu chi; chấm công; nhật ký lái xe.
- Đơn vị: 1 công ty, 2 quầy (Thái Hòa, Hiển Nhơn). Giữ cơ chế đơn vị nhưng giai đoạn 1 chỉ 1 đơn vị "Đại Nội".

NGƯỜI DÙNG (~47 người): giam_doc 3 · ke_toan · dieu_hanh · ban_ve 3 (quầy) · lai_xe 29 (+ cờ is_leader = Tổ trưởng, 2 tổ
"Thái Hòa" / "Thế Miếu") · kinh_doanh · ctv 5 · ky_thuat. Lái xe chỉ dùng điện thoại; quầy dùng máy tính bảng / laptop.

HỆ THỐNG ĐANG CHẠY (KHÔNG được làm gián đoạn)
- CRM cũ: legacy/index.html trên Vercel (crm.xedienhoangthanhhue.vn), Supabase project hiện tại (production, có dữ liệu thật).
- Luật máy chủ đã chạy: legacy/sql/01→20 (khoá tiền, nhật ký, hàng lượt, chống trùng xe...). Bản mới phải giữ NGUYÊN
  hành vi nghiệp vụ và KHÔNG được yếu hơn về bảo mật.
- GPS: GoTrack (Anh Minh GPS) qua API, 2 tài khoản (GPS_APIKEY, GPS_APIKEY_2), 30 xe; mã xe GPS = mã xe CRM (vd "71").
- Web khách hàng (xedienhoangthanhhue.vn) là project riêng — NGOÀI phạm vi, không đụng tới.
- Ngân hàng: VietQR (img.vietqr.io) cho QR chuyển khoản; chưa có API xác nhận tiền về (nhân viên bấm xác nhận).

DỮ LIỆU NHẠY CẢM: SĐT + tên khách, thông tin xuất hoá đơn (MST, địa chỉ công ty), SĐT nhân viên, mã kích hoạt,
toạ độ chấm công, ảnh trả khách (có thể có mặt khách), số tài khoản ngân hàng công ty.

STACK: Next.js (App Router) + Vercel, Supabase (Postgres, Auth, RLS, RPC, Realtime, Storage, pg_cron), TypeScript strict,
Tailwind (+ shadcn/ui chỉ cho thành phần nền, phải đổi theme cho giống legacy), Zod, Vitest, pgTAP, Playwright, Biome, pnpm.
PWA cho app lái xe (cài lên màn hình chính, camera, định vị).
Múi giờ: Asia/Ho_Chi_Minh. Ngôn ngữ giao diện: tiếng Việt có dấu đầy đủ (câu chữ lấy y nguyên legacy).
Vùng: Vercel sin1, Supabase ap-southeast-1.

GIAO DIỆN: giống HỆT bản hiện tại (xem 03_GIAO_DIEN.md và legacy/index.html). Người dùng đã quen — không "làm đẹp lại".

TRƯỚC KHI VIẾT CODE
1. Đọc AGENTS.md, PHU_LUC_LOI_DA_GAP.md.
2. Next.js bản mới: đọc node_modules/next/dist/docs/ trước khi dùng API.
3. Ghi giả định và câu hỏi mở vào docs/HUMAN_TODO.md (đã có sẵn danh sách khởi đầu). Không tự quyết nghiệp vụ, tiền, pháp lý.

Việc đầu tiên: dựng khung theo 01_HA_TANG.md, CI xanh với trang đăng nhập (giống màn đăng nhập legacy). Chưa làm tính năng.
```
