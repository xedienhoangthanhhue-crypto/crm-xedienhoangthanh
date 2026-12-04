# PROMPT 8 — Rà soát trước go-live (mỗi đợt + trước khi tắt legacy)

```text
Rà soát độc lập repo CRM Xe Điện Hoàng Thành v2 như người chưa từng thấy code. Chỉ báo cáo, không sửa trừ khi được yêu cầu.
Mỗi phát hiện: file + dòng, mô tả, kịch bản gây lỗi (ai bấm gì, lúc nào, giờ cao điểm), mức độ, cách sửa. Không in lại bí mật tìm được.

Làm đủ 23 mục của PROMPT 8 bộ chung, CỘNG:
TIỀN
24. Có đường nào client tự đặt amount, overtime_amount, ctv_commission, paid, reconciled, started_at, ended_at không (gọi PostgREST trực tiếp bằng token quầy / lái xe)?
25. Mọi chỗ in vé / phiếu bù giờ có chờ máy chủ lưu xong và in đúng số máy chủ trả không?
26. Thứ tự trigger BEFORE trên orders; trigger dựa vào new.* trước khi guard khôi phục?
27. Tranh chấp: 2 quầy cùng xe; 2 lái xe cùng đoàn trả khách cùng giây; XE VỀ của quầy cùng lúc lái xe bấm trả khách; nhường lượt khi đoàn đã chạy; tan ca rồi quay lại.
HÀNG LƯỢT
28. Lái xe / tổ trưởng có tự chen hàng, sửa số chuyến, nhận xe người khác, né bù giờ được không? Điểm danh lượt có kiểm khoảng cách ở MÁY CHỦ không?
29. Realtime có làm điện thoại lái xe tải lại dữ liệu lớn không?
DỮ LIỆU CÁ NHÂN
30. Lái xe có đọc được SĐT khách ở đâu NGOÀI nút "Xem SĐT khách" của đơn mình đang giữ (API, realtime payload, HTML, danh sách) không? CTV có đọc khách CTV khác không?
31. Mã kích hoạt, mã GPS, khóa Gemini có lọt vào repo / bundle / log không?
GIAO DIỆN
32. Màn hình nào lệch legacy mà không có lý do trong PR?

Đầu ra: bảng tóm tắt theo mức độ, chi tiết, thứ tự sửa, việc cần người làm.
Gợi ý: cho 2 AI khác nhau rà độc lập rồi đối chiếu chéo (cách đã làm với bản legacy tìm ra 25 + 18 lỗi).
```
