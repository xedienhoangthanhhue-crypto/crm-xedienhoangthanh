# PROMPT 6 — Hiệu năng (29 điện thoại 4G + 2 quầy trong giờ cao điểm)

```text
Áp dụng PROMPT 6 của bộ chung + các điểm riêng dưới đây. Đo trên staging với mạng 4G giả lập (Fast 3G/4G throttling).
```

## Vấn đề lớn nhất của legacy (phải giải quyết)
Mỗi thay đổi (bán vé, đón, trả khách...) làm MỌI máy đang mở tải lại toàn bộ đơn + phiếu chi 30 ngày và vẽ lại 14 màn hình.
Cao điểm ~100 lượt xe → vài trăm lần × 35 máy.

## Quy tắc
1. **Realtime theo vai trò, chỉ đẩy dòng thay đổi**:
   - Lái xe: kênh `driver_status` hôm nay + đơn có mã mình (qua RPC), số đơn chờ. Không bao giờ nhận danh sách đơn.
   - Quầy: đơn HÔM NAY của quầy + đơn chờ/đang chạy + xe. Cập nhật cục bộ từng dòng (không refetch toàn bộ).
   - Văn phòng: Tổng quan đọc số liệu tổng hợp từ RPC (cache 15–30s), không tải đơn chi tiết.
2. Dữ liệu 30 ngày / lịch sử chỉ tải khi mở Báo cáo, Đối soát kỳ, Bán vé lọc ngày cũ — phân trang con trỏ.
3. Chỉ render màn đang mở; thư viện nặng (bản đồ, biểu đồ, xuất Excel) dynamic import / server.
4. Ngân sách: mở màn Lái xe trên 4G LCP < 2,5s, JS ban đầu < 150KB gzip; bấm "ĐÃ ĐÓN KHÁCH"/"BÁN" phản hồi < 500ms p95; `queue_dispatch` < 50ms; RPC p95 < 50ms.
5. Ảnh trả khách nén 1280px JPEG trên điện thoại trước khi upload (như legacy); xem ảnh qua link ký ngắn hạn, không tải ảnh gốc ở danh sách.
6. GPS: `/api/gps` cache 15s dùng chung mọi người; client chỉ gọi khi tab bản đồ đang mở.
7. Index: orders(created_at), orders(status, created_at), orders(driver_codes) GIN hoặc bảng phân công riêng, driver_status(day, state, queued_at), ctv_leads(day, phone_last3), change_log(at), change_log(tbl,row_key).

## Nghiệm thu
Bảng số đo p95 trên staging trong lúc chạy mô phỏng tải đồng thời (04_KIEM_THU_CI.md): mỗi chỉ số đạt ngân sách; dung lượng dữ liệu tải về của 1 điện thoại lái xe trong 1 buổi sáng < 5 MB (không tính ảnh).
