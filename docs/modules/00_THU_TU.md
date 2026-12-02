# Thứ tự làm module và checklist chung

Mỗi module là 1 phiên Claude Code. Thứ tự theo nơi tiền đi qua nhiều nhất (chuyển người dùng sớm nhất):

| # | Module | Người dùng | Chuyển đợt |
|---|---|---|---|
| M01 | Đăng nhập, kích hoạt, khung giao diện | Tất cả | 1 |
| M02 | Bán nhanh (quầy) | Quầy vé | 1 |
| M03 | Vé / phiếu thu / phiếu bù giờ (in 80mm, VietQR) | Quầy | 1 |
| M04 | Khách CTV giữ chỗ (MỚI) | CTV + quầy | 1 |
| M05 | Lái xe & hàng lượt (PWA điện thoại) | 29 lái xe, tổ trưởng | 2 |
| M06 | Nhật ký lái xe: kiểm xe, đổi xe, làm thay, khách dọc đường, báo hỏng | Lái xe, điều hành | 2 |
| M07 | Điều xe + Bán vé (danh sách đơn) | Điều hành, quầy | 2 |
| M08 | Đội xe & định vị GPS | Điều hành, kỹ thuật, quầy | 2 |
| M09 | Đối soát tiền & phiếu chi | Kế toán, giám đốc | 3 |
| M10 | CTV & hoa hồng | Kinh doanh, CTV, kế toán | 3 |
| M11 | Nhân sự, chấm công định vị, bảng giá | Giám đốc, kế toán | 3 |
| M12 | Tổng quan & báo cáo | Giám đốc | 3 |
| M13 | Cài đặt: phân quyền, tài khoản ngân hàng, nhật ký, chất lượng dịch vụ | Giám đốc | 3 |

## Checklist bắt buộc cho MỖI module (PROMPT 4 của bộ chung)
1. Migration: bảng/cột mới + RLS + index + trigger audit (`change_log`). Tương thích ngược với legacy.
2. Migration: modules/permissions của module, gán vai trò mặc định (02_DATABASE_PHAN_QUYEN.md §5), rebuild quyền.
3. `permission-keys.ts` khớp bảng.
4. `src/features/<ten>/` đủ cấu trúc chuẩn.
5. Route + mục menu bọc `<Can perm>`; menu, tiêu đề, phụ đề GIỐNG legacy (03_GIAO_DIEN.md §3).
6. RPC cho mọi thao tác ghi: `assert_perm` dòng đầu, audit bên trong, lỗi tiếng Việt cụ thể.
7. Server Action 5 bước, `ActionResult`.
8. Form react-hook-form + zodResolver; không gửi dữ liệu đã che.
9. Ngày giờ qua `formatDateTime`; "hôm nay" theo giờ VN tính ở máy chủ.
10. Test: pgTAP (cho phép + từ chối + bất biến tiền), Vitest domain ≥ 90%, 1 Playwright luồng chính, axe.
11. Ảnh chụp màn hình mới đặt cạnh màn hình legacy tương ứng (desktop + điện thoại) trong PR.
12. Cập nhật `docs/SO_GHI_THAY_DOI.md`.
