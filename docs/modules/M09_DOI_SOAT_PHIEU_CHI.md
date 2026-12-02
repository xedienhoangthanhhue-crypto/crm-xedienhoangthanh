# M09 — Đối soát tiền & phiếu chi (tab `finance`, "Mục 5/7")

## Đối soát
- Ô tổng theo NGÀY chọn (mặc định hôm nay, giờ VN): Tổng thu ghi nhận, Đã đối soát / Chờ đối soát, Chi phí vận hành **& hoa hồng CTV**, Lợi nhuận gộp, biên %.
- Bảng giao dịch: thu bán vé (mỗi đơn) + chi (mỗi phiếu chi). Lọc theo cách trả (Tiền mặt gồm cả "Tiền mặt (lái xe thu)"; Chuyển khoản; Ví) và trạng thái đối soát.
- "Xác nhận khớp" từng đơn và "Đối soát tất cả khoản chờ": CHỈ đơn đã thu tiền + Hoàn tất (`finance.reconcile`); bỏ qua đơn khác kèm thông báo số đơn bị bỏ.
- Đơn đã đối soát mà phát sinh bù giờ → tự về "chờ đối soát".
- **Biên bản chốt ca** (mới, dùng bảng `shift_closings` đang trống): quầy nhập tiền mặt đếm được → máy chủ so với tiền mặt hệ thống (gồm tiền lái xe đã nộp) → chênh lệch, người chốt, giờ; sau chốt, đơn của ca bị khoá (chỉ kế toán mở lại, MFA + lý do).
- "Lái xe đã nộp" (khách dọc đường), "Đã thu" (CK xác nhận sau): RPC `mark_paid` (quầy/điều hành; lái xe không tự đánh).

## Phiếu chi
- Modal "🧾 Lập phiếu chi vận hành": nội dung, loại (Sửa chữa xe / Sạc điện / Văn phòng phẩm / Ăn uống / Khác), **người nhận tiền (bắt buộc)** + SĐT, xe (nếu có), cách chi,
  bảng món (tên, SL, ĐVT, đơn giá) — tạm tính không âm; máy chủ tự cộng tổng, ép SL/đơn giá ≥ 0, mã PC-yymmdd-… do máy chủ cấp.
- "Xem phiếu chi" chi tiết + in. Sửa: giám đốc/kế toán; xoá: giám đốc (mềm, có lý do).

## Nghiệm thu
- Tổng thu ô "hôm nay" = tổng đơn hôm nay (không cộng 30 ngày như legacy).
- Đối soát đơn chưa thu → từ chối ở MÁY CHỦ, không chỉ ở nút.
