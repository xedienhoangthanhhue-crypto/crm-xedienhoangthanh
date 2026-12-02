# M01 — Đăng nhập, kích hoạt, khung giao diện

## Nghiệp vụ
- Đăng nhập: **SĐT + mật khẩu** (email ảo `<sđt>@nv.xedienhoangthanh.vn` phía sau, người dùng không thấy email).
- Kích hoạt lần đầu: SĐT + **mã kích hoạt 6 số** (quản lý gửi riêng từng người) + đặt mật khẩu 2 lần. Trigger `link_staff_on_signup` gắn tài khoản vào `staff`.
- Sau đăng nhập, vào màn hình theo vai trò: quầy → **Bán nhanh**; lái xe → **Lái xe & Hàng lượt** (chỉ màn này, không sidebar); CTV → **Khách CTV** (M04); còn lại → Tổng quan.
- Header: ô "Tra nhanh 3 số cuối SĐT" (ẩn với lái xe/CTV), nút "📍 Điểm danh" (M11), tên người dùng + chức danh, Đăng xuất.
- Đăng xuất: POST, xoá mọi dữ liệu trong bộ nhớ, tải lại trang.

## Cải tiến so với legacy (bắt buộc)
- Quản lý cấp **mã kích hoạt mới** khi nhân viên quên mật khẩu (RPC `staff_reset_activation`, MFA, audit) — legacy phải xoá tài khoản tay trên Supabase.
- Giới hạn thử sai mã kích hoạt (5 lần / 15 phút / SĐT).
- SĐT chuẩn hoá một hàm duy nhất ở client và DB (`84…`→`0…`).
- Quyền hiển thị đọc từ `my_access()`, KHÔNG đọc bảng tick lưu trên máy (lỗi legacy #13).

## Giao diện
Giống legacy: màn đăng nhập phủ toàn trang (`#authOverlay`), 2 tab "Đăng nhập" / "Kích hoạt tài khoản", sidebar `royal-gradient` 288px, logo + "Hoàng Thành CRM" chữ `font-serif` màu `royalGold-400`. Xem 03_GIAO_DIEN.md.

## Nghiệm thu
- Lái xe đăng nhập chỉ thấy màn Lái xe; gõ URL trang khác bị chuyển về.
- Nhân viên `active = false` không đăng nhập được.
- E2E: kích hoạt → đăng nhập → đăng xuất → người khác đăng nhập thấy đúng menu của họ.
