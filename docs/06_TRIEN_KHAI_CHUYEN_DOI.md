# PROMPT 7 — Triển khai và chuyển đổi từ legacy (không dừng bán vé ngày nào)

```text
Chuẩn bị triển khai CRM v2 theo PROMPT 7 của bộ chung, với chiến lược "thay dần" dưới đây.
```

## Hạ tầng
- Supabase production = project HIỆN TẠI (dữ liệu thật). **Nâng gói Pro trước đợt 1** (backup hằng ngày; gói miễn phí không có backup tải về, tạm dừng khi không hoạt động).
- Supabase staging = project mới, dữ liệu giả (seed từ cấu trúc thật, nhân viên giả).
- Vercel: project mới `hoang-thanh-crm-v2`, gói Pro (dùng thương mại), env Production/Preview tách riêng, Deployment Protection cho Preview.
- Env production: GPS_APIKEY, GPS_APIKEY_2 (copy từ project legacy — người dùng tự nhập, agent không nhập mã), SUPABASE_SECRET_KEY.
- Domain: giai đoạn chuyển dùng `app.xedienhoangthanhhue.vn` (CNAME tại PA Việt Nam → cname.vercel-dns.com); xong hết mới trỏ `crm.` sang v2, legacy giữ ở `hoang-thanh-crm.vercel.app` 30 ngày để quay lại.

## Chuyển đổi dữ liệu (cùng database → không phải chép dữ liệu)
1. Baseline migration = cấu trúc production hiện tại (02_DATABASE_PHAN_QUYEN.md §1).
2. Migration chỉ BỔ SUNG (bảng quyền, ctv_leads, order_seq, quality_feedback, RPC mới). Không đổi tên / xoá cột legacy đang dùng.
3. Mã đơn: legacy sinh `HD-yymmdd-hhmmssNNN` ở client; v2 dùng `next_order_code()`; hai kiểu cùng tồn tại được (cột code unique).
4. Dữ liệu chỉ có trên máy ở legacy (nhân sự thêm tay, CTV thêm tay, phản hồi khách, bảng tick quyền) → KHÔNG có trên máy chủ; nhập lại tay nếu cần (HUMAN_TODO).
5. Khi legacy tắt hẳn: migration bỏ policy ghi trực tiếp (orders, vehicles, driver_status...) để chỉ còn RPC; bỏ cột/bảng thừa ở release sau.

## Chuyển người dùng theo đợt (mỗi đợt có cổng nghiệm thu, không đạt thì kéo dài, legacy vẫn chạy)
| Đợt | Người dùng | Module | Cổng nghiệm thu |
|---|---|---|---|
| 1 | 2 quầy + CTV | M01–M04 | 3 ngày bán song song không lệch tiền với sổ quầy; in vé đúng; khách CTV chạy thật |
| 2 | 29 lái xe + tổ trưởng + điều hành | M05–M08 | 1 tuần: mọi đơn Hoàn tất, không kẹt hàng lượt, lái xe tự cài PWA |
| 3 | Kế toán + giám đốc | M09–M13 | 1 tháng đối soát khớp; chốt ca chạy; báo cáo khớp SQL |
- Trong đợt 1: quầy dùng v2, lái xe vẫn dùng legacy → hai bản phải nói chuyện được qua cùng bảng (đơn v2 tạo phải hiện ở app lái xe legacy và ngược lại). Test kỹ điều này.
- Đào tạo: mỗi đợt 1 trang hướng dẫn A4 theo vai trò (ảnh chụp màn hình thật).

## Phát hành
merge main → staging tự động → UAT (anh Huy + 1 quầy + 1 lái xe) → tag vX.Y.Z → duyệt → migration production → Vercel promote → theo dõi 30 phút giờ thấp điểm (sau 17h).
KHÔNG phát hành 7h–10h sáng. Sự cố: Vercel Instant Rollback cho app; DB viết migration sửa tiếp.

## Giám sát
Sentry (scrub SĐT), Vercel Observability, Supabase Query Performance, cron job hết hạn lead CTV, dung lượng DB + kho ảnh (`tra-khach`) > 70%, đăng nhập sai liên tiếp, xuất dữ liệu.

## Sao lưu
Backup hằng ngày (Pro); mỗi tháng pg_dump mã hoá lưu Google Drive công ty; mỗi quý diễn tập khôi phục vào staging.
