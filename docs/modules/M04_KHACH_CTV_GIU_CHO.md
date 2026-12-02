# M04 — Khách CTV giữ chỗ (MỚI)

## Bài toán
CTV đứng ngoài cổng G1/G2 tư vấn khách. Khách đồng ý đi xe nhưng còn đi bộ vào quầy. Cần: quầy nhận ra "khách này do CTV nào giới thiệu"
chỉ bằng **3 số cuối SĐT**, bán vé nhanh, tính đúng hoa hồng CTV, và đơn vào hàng chờ như mọi đơn khác.

## Luồng
**1. CTV ghi khách (điện thoại CTV, route `/ctv/khach`)**
- Form: **SĐT khách (bắt buộc)**, tên khách, số khách (mặc định 2), gói muốn đi (8 nút như Bán nhanh, có giá/xe), ghi chú.
- Bấm **Lưu** → RPC `lead_create`: máy chủ ghi ctv_code = người gọi, day = hôm nay (giờ VN), chuẩn hoá SĐT, phone_last3.
- Cùng SĐT đã có lead 'moi' hôm nay (của bất kỳ CTV nào) → báo "Khách này đã được CTV … ghi lúc …" (không ghi trùng, không lộ SĐT đầy đủ).
- Danh sách "Khách tôi tư vấn hôm nay": giờ, tên, SĐT (của mình nên thấy đủ), số khách, gói, trạng thái **Chưa tới quầy** / **Đã mua vé (mã đơn, số xe)** / Hủy.
- CTV được hủy lead của mình khi còn 'moi'.

**2. Quầy tra 3 số cuối (Bán nhanh, M02)**
- Ô "Khách CTV: 3 số cuối SĐT" → gõ đủ 3 số → RPC `lead_lookup(last3)` (debounce 250ms): trả lead 'moi' HÔM NAY khớp, SĐT CHE (`090****101`).
- Hiện thẻ: *"Đã đặt ngoài kia · Anh Nam · 4 khách · 60 phút · CTV Trần Linh Đan · 08:15"*. Nhiều kết quả → danh sách chọn.
- Bấm **Dùng** → điền sẵn: số khách, gói, nguồn = CTV, CTV = đúng người, tên khách; giữ lead_id (SĐT không gửi ngược lên — máy chủ lấy từ lead).
- Quầy vẫn được sửa số khách / gói nếu khách đổi ý.

**3. Bán + xếp hàng chờ**
- BÁN → `sell_order(..., lead_id)`: trong CÙNG giao dịch kiểm lead còn 'moi' + hôm nay, gắn ctv_code + SĐT từ lead vào đơn, chuyển lead 'da_mua' + order_code + used_by.
- Đơn đi như đơn thường: giá máy chủ, vào hàng chờ, giao lái xe đầu hàng; Hoàn tất → hoa hồng CTV tự chốt (số xe × mức CTV).

**4. Hết hạn**: pg_cron 23:59 giờ VN chuyển lead 'moi' của ngày → 'het_han'.

**5. Thống kê** (M10): theo CTV, theo ngày/tháng: số lead, số đã mua, tỉ lệ chuyển đổi, số xe, hoa hồng.

## Quyền
- `lead.create` (ctv, kinh_doanh): tạo/xem/hủy lead của mình.
- `lead.lookup` (ban_ve, dieu_hanh, giam_doc): tra 3 số cuối, chỉ thấy lead hôm nay, SĐT che, giới hạn 60 lần tra/phút/người, KHÔNG audit mỗi lần tra (chỉ audit khi Dùng + bán).
- `lead.report` (giam_doc, ke_toan, kinh_doanh).
- Lái xe không có quyền nào ở module này.

## Bảng `ctv_leads`
id uuid pk, day date default giờ VN, created_at, ctv_code text (máy chủ ghi), customer_name, phone (chuẩn hoá, CHECK 10 số bắt đầu 0),
phone_last3 text generated, guests int CHECK 1–99, route_code fk routes, note, status CHECK in ('moi','da_mua','huy','het_han'),
order_code, used_by, used_at. Index (day, phone_last3) where status='moi'. Unique (day, phone) where status='moi'. RLS: CTV đọc lead của mình; còn lại chỉ qua RPC.

## Nghiệm thu
- CTV A không thấy lead của CTV B; lái xe gọi PostgREST không đọc được bảng.
- 2 quầy cùng bấm Dùng + BÁN 1 lead → chỉ 1 đơn gắn lead; đơn kia báo "Khách này vừa được quầy khác bán".
- Lead hôm qua không hiện khi tra hôm nay.
- Hoa hồng CTV của đơn từ lead đúng = số xe × mức CTV khi Hoàn tất.
- Giao diện: form CTV theo phong cách màn Lái xe (nút to, điện thoại); ô tra ở Bán nhanh cùng phong cách ô "Tra nhanh 3 số cuối".
