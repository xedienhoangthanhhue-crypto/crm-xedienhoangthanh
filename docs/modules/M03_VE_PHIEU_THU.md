# M03 — Vé, phiếu thu, phiếu bù giờ (in 80mm)

## Nghiệp vụ
- **🎫 VÉ XE ĐIỆN** (kiêm phiếu thu, số VE-<mã đơn>): in ngay khi bán xong (tiền đã thu). Gồm: logo/tên công ty, MST, địa chỉ, hotline;
  mã đơn, giờ (giờ VN), quầy, gói, số khách, số xe, xe được giao (nếu có), tiền vé, cách trả, nhân viên thu (NGƯỜI TẠO ĐƠN, không phải người đang xem),
  dòng "Trình vé khi lên xe", thông tin hoá đơn công ty nếu có. Khách dọc đường: dòng "Lái xe … thu tiền mặt, nộp lại quầy".
- **⏱️ PHIẾU THU BÙ GIỜ** (BG-<mã đơn>): chỉ khi xe về quá giờ; số tiền = bù giờ máy chủ chốt (không phải số quầy gõ); kèm QR VietQR nội dung `<mã>-BG` nếu CK.
- Không phải hoá đơn VAT (ghi rõ). Nút "🎫 In vé" trên mọi đơn để in lại.
- "Copy gửi Zalo": chép nội dung vé dạng chữ.
- QR VietQR: `https://img.vietqr.io/image/<bank>-<số TK>-compact2.png?amount=&addInfo=&accountName=` lấy tài khoản mặc định trong `app_settings.bank_accounts`.
  Vé CK đã thu KHÔNG in dòng cảnh báo "chưa cài tài khoản" (lỗi legacy #17).

## Kỹ thuật
- Trang in riêng `/in/ve/[code]` (server render, dữ liệu từ RPC, kiểm quyền), CSS `@page { size: 80mm auto }`, tự gọi `window.print()`.
- Giữ bố cục, cỡ chữ, thứ tự dòng y hệt hàm `receiptHtml` trong legacy/index.html.

## Nghiệm thu
- In thử trên khổ 80mm: giống bản legacy từng dòng.
- Phiếu bù giờ in đúng số máy chủ (kể cả khi bị kẹp trần).
