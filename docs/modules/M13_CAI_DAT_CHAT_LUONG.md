# M13 — Cài đặt, phân quyền, tài khoản ngân hàng, nhật ký, chất lượng dịch vụ

## Phân quyền (thay "bảng tick lưu trên máy" của legacy — vốn KHÔNG có hiệu lực)
- Ma trận vai trò × quyền (checkbox), quyền theo người (Kế thừa / Cho phép / Cấm, cột Kết quả), bật/tắt module.
- RPC quản trị: MFA, chống leo quyền, không tự sửa quyền mình, audit người thực hiện thật.

## Tài khoản ngân hàng (QR chuyển khoản)
- Nhiều tài khoản (`app_settings.bank_accounts`): ngân hàng (chọn danh sách, có BIDV), số TK, tên chủ TK, mặc định.
  Hiện tại: BIDV công ty (mặc định) + BIDV cá nhân. Sửa cần `settings.bank_accounts` + MFA; người nhập là người dùng (AI/agent không nhập số tài khoản).
- Xem thử QR ngay trong màn cài đặt.

## Cấu hình chung
Giờ vào ca, cho phép trễ, bán kính điểm danh, ước tính phút gói T06–T08, quầy mặc định.

## Nhật ký
Màn xem `change_log` (lọc theo bảng, mã, người, ngày; hiện trước/sau). Chỉ giám đốc, kế toán.

## Chất lượng dịch vụ (legacy chỉ lưu trên máy → chuyển máy chủ)
Ghi phản hồi khách, đánh giá sao, sự cố, đồ thất lạc; gắn với đơn / xe / lái xe; trạng thái xử lý; người xử lý.

## Bỏ khỏi bản mới
Màn "giả lập vai trò", "sao lưu JSON trên máy", "quy trình 6 bước / lộ trình nghiệm thu" trình diễn của legacy.
