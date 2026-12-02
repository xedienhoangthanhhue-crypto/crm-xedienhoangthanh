# Giao diện — GIỐNG HỆT bản đang dùng

Người dùng (quầy, lái xe, giám đốc) đã quen giao diện hiện tại. **Không thiết kế lại.** Bản mới chỉ được khác ở chỗ sửa lỗi
hoặc chức năng mới; khi đó vẫn dùng đúng màu, chữ, kiểu nút của bản cũ.

Nguồn sự thật: `legacy/index.html`. Trước khi làm một màn hình: mở file này (hoặc chạy nó với `?demo=1` để có dữ liệu giả),
chụp màn hình gốc ở desktop 1440px và điện thoại 375px, làm bản mới rồi đặt 2 ảnh cạnh nhau trong PR.

## 1. Token thiết kế (đưa vào tailwind.config + CSS variables)
```js
fontFamily: { sans: ['"Be Vietnam Pro"', 'Inter', 'sans-serif'], serif: ['"Playfair Display"', 'Georgia', 'serif'] }
// next/font: Be Vietnam Pro 300/400/500/600/700, Playfair Display 600/700, subset vietnamese
colors: {
  imperial:  { 50:'#FAF7F2', 100:'#F3ECF9', 500:'#6B21A8', 600:'#581C87', 700:'#4C1D95', 800:'#3B0764', 900:'#1A0533' },
  royalGold: { 400:'#F5C842', 500:'#D4A017', 600:'#B4820C' }
}
```
```css
body { font-family:'Be Vietnam Pro',sans-serif; background:#F8FAFC; color:#0F172A }
.royal-gradient { background:linear-gradient(135deg,#1A0533 0%,#3B0764 55%,#4C1D95 100%) }
.gold-gradient  { background:linear-gradient(135deg,#D4A017 0%,#F5C842 100%) }
.nav-item.active { background:linear-gradient(90deg,rgba(212,160,23,.22),rgba(212,160,23,.05)); color:#F5C842; border-left:3px solid #F5C842; font-weight:600 }
.custom-scrollbar::-webkit-scrollbar { width:6px;height:6px } /* thumb rgba(107,33,168,.25) bo tròn */
```
Màu trạng thái giữ như legacy: sẵn sàng emerald, đang chạy blue, sắp về amber (nhấp nháy), quá giờ rose/đỏ, ngừng/khác slate.
Icon: **lucide** (cùng tên icon legacy dùng qua `data-lucide`), emoji giữ nguyên chỗ legacy dùng emoji (🛺 🎫 📍 🔙 ⏱️ 🔔 📷 🙋 🔥 …).

## 2. Khung trang (desktop ≥ lg)
- **Sidebar trái** 288px (`w-72`), nền `royal-gradient`, viền phải `border-amber-500/20`, chữ trắng:
  - Đầu: logo + "Hoàng Thành CRM" (`font-serif font-bold text-royalGold-400`) + dòng phụ nhỏ `text-purple-200/80`.
  - Khối vai trò: "Vai trò" + tên vai trò `text-royalGold-400` (bỏ nút "Đổi" giả lập).
  - Nút **Bán nhanh** nổi bật `gold-gradient` chữ đậm tối; nút **Lái xe & Hàng lượt** nền `emerald-600/80`; rồi 7 mục:
    Tổng quan (1/7), Bán vé (2/7), Điều xe (3/7), Đội xe (4/7), Đối soát tiền (5/7), CTV & Hoa hồng (6/7), Nhân sự & Bảng giá (7/7)
    (`text-xs text-purple-100 hover:bg-white/10`, mục đang mở dùng `.nav-item.active`). Thêm mục mới "Khách CTV" cùng kiểu, cạnh CTV & Hoa hồng.
  - Chân sidebar: "CTCP ĐT TM Hoàng Thành", địa chỉ, hotline, MST (giữ câu chữ).
- **Header** trên nội dung: huy hiệu nhỏ (badge "Mục 2/7"/"Quầy vé"/"Lái xe"), tiêu đề + phụ đề lấy NGUYÊN VĂN từ `VIEW_META` của legacy, ô "Tra nhanh 3 số cuối SĐT…" có icon search, nút "📍 Điểm danh", tên người dùng, Đăng xuất.
- **Điện thoại**: sidebar trượt từ trái + lớp phủ `bg-slate-900/60`, nút menu ở header. Màn lái xe và CTV KHÔNG có sidebar.
- Thẻ nội dung: nền trắng, bo `rounded-xl`/`rounded-2xl`, viền `border-slate-200`, chữ `text-xs`/`text-sm` như legacy.
- **Modal**: phần đầu `royal-gradient`, tiêu đề `text-sm font-bold text-royalGold-400`, phụ đề `text-[11px] text-purple-200`, nút đóng X `text-purple-200`.
- **Toast** góc màn hình: thành công `royal-gradient` viền trái `royalGold-400`; cảnh báo amber-600; lỗi rose-700; tự tắt 4 giây, có ✕.

## 3. Bảng tiêu đề màn hình (lấy nguyên văn)
| Màn | badge | title | subtitle |
|---|---|---|---|
| quick | Quầy vé | Bán nhanh | Chọn số khách → gói → thanh toán → BÁN. Xe tự giao, xe về bấm XE VỀ |
| drivers | Lái xe | Lái xe & Hàng lượt | Vào ca → nhận xe → điểm danh lượt → đón khách → trả khách. Hàng chung tại Điện Thái Hòa |
| dashboard | Mục 1/7 | Tổng quan vận hành | Doanh thu, số khách, hàng chờ, xe đang chạy và cảnh báo tự động |
| ticketing | Mục 2/7 | Bán vé | Tạo đơn, tra cứu 3 số cuối SĐT, nguồn khách và CTV giới thiệu |
| dispatch | Mục 3/7 | Điều xe | Hàng chờ, gợi ý xe chạy ít chuyến, đồng hồ đếm ngược và cảnh báo quá giờ |
| fleet | Mục 4/7 | Đội xe | Thêm/sửa xe, biển số, tài xế phụ trách, trạng thái sạc và bảo trì |
| finance | Mục 5/7 | Đối soát tiền | Giao dịch tiền mặt / chuyển khoản, chi phí và đối soát cuối ca |
| marketing | Mục 6/7 | CTV & Hoa hồng | Hoa hồng tự động theo số xe cho 5 cộng tác viên, xuất Excel |
| hr | Mục 7/7 | Nhân sự & Bảng giá | Danh sách nhân sự và bảng giá tuyến (sửa giá trực tiếp) |
| ctv-khach (mới) | CTV | Khách CTV giữ chỗ | Ghi SĐT khách đã tư vấn ngoài cổng → quầy gõ 3 số cuối là bán được |

## 4. Màn đặc thù (xem kỹ trong legacy trước khi làm)
- **Bán nhanh**: nút −/+ và ô số khách `h-14 text-3xl font-extrabold border-2 border-imperial-600`; 8 nút gói lớn 2 cột; nút thanh toán; nút BÁN to `gold-gradient`;
  mục gấp `<details id="qsMore">` cho tên/SĐT/nguồn/CTV/hoá đơn; cột phải danh sách đang chạy / chờ / về bãi; khung QR toàn khối khi chuyển khoản.
- **Lái xe**: nút cực to (`py-5 rounded-2xl text-xl font-extrabold`) xanh dương NHẬN XE, xanh lá ĐIỂM DANH LƯỢT, vàng toàn màn TỚI LƯỢT, thẻ "⬆️ Trên bạn (đi trước)" / "⬇️ Dưới bạn (đi sau)",
  "📋 Xem cả hàng lượt (N người)" dạng `<details>`, dòng của mình `bg-emerald-100`; camera trả khách toàn màn hình có đồng hồ và dấu chữ trên ảnh.
- **Bản đồ**: Leaflet, biển tên địa điểm có viền màu (xem M08), ghim xe dạng viên thuốc `.gps-pin` có mã xe.
- **Vé 80mm**: y hệt `receiptHtml` (M03).
- **Màn đăng nhập**: phủ toàn trang, 2 tab, ô SĐT / mật khẩu / mã kích hoạt như legacy.

## 5. Được phép khác legacy
- Bỏ: nút "Đổi" vai trò giả lập, bảng RBAC giả, các màn "Giao diện x/12" trình diễn, dữ liệu mẫu.
- Sửa lỗi hiển thị đã biết (PHU_LUC_LOI_DA_GAP.md), thêm trạng thái loading / lỗi rõ ràng, khả năng truy cập (axe không lỗi nghiêm trọng).
- Chữ hiển thị qua `src/shared/i18n/vi.ts` nhưng NỘI DUNG giữ nguyên câu của legacy.
