# Việc NGƯỜI phải quyết / làm (không giao cho agent)

## Cần Sếp / anh Huy chốt trước khi code phần liên quan
- [ ] Duyệt làm bản v2 (phương án B, ~12 tuần) — ai làm, ngân sách, quyền sở hữu mã nguồn, bảo hành.
- [ ] Quy tắc bù giờ: quầy được miễn/giảm tối đa bao nhiêu? Ai duyệt miễn toàn bộ?
- [ ] Ai được HỦY đơn, ai được hoàn tiền, cách ghi hoàn tiền.
- [ ] Khách CTV giữ chỗ: giữ trong ngày hay theo giờ? 1 khách 2 CTV cùng ghi thì tính cho ai (đề xuất: người ghi trước)?
- [ ] CTV: Best Seller 200k/tháng, lịch ca G1/G2, điểm danh CTV — làm đợt nào?
- [ ] Chốt ca: quầy chốt mấy lần/ngày, ai đếm tiền, chênh lệch xử lý thế nào.
- [ ] Ước tính phút gói T06/T07/T08 (đang 20/25/25) — xác nhận.
- [ ] Ranh giới với Quy chế: kỷ luật (nhắc nhở → cam kết → đình chỉ) chỉ ghi nhận hay hệ thống tự xử lý?
- [ ] Tính lương: công thức (chưa có).
- [ ] Xác nhận chuyển khoản tự động: hỏi BIDV có API / dịch vụ báo có không, chi phí.
- [ ] Hoá đơn điện tử: kế toán dùng nhà cung cấp nào (MISA, Viettel…)?
- [ ] Thời hạn lưu SĐT khách, ảnh trả khách (luật sư / kế toán xác nhận) — mặc định đề xuất: ảnh 90 ngày, SĐT 2 năm.

## Việc làm tay
- [ ] Nâng Supabase Pro (thanh toán) — người dùng tự làm.
- [ ] Vercel Pro cho project v2 — người dùng tự làm.
- [ ] Nhập GPS_APIKEY, GPS_APIKEY_2, SUPABASE_SECRET_KEY vào Vercel v2 — người dùng tự nhập.
- [ ] Tạo bản ghi DNS `app.` (rồi `crm.`) tại PA Việt Nam.
- [ ] Nhập lại vào máy chủ: nhân sự / CTV thêm tay trên máy ở legacy (nếu có), xác nhận danh sách 47 người + SĐT.
- [ ] Cấp lại mã kích hoạt cho người chưa kích hoạt (Sếp NS-01, lái xe, quầy NS-11/12/13).
- [ ] Dọn tài khoản thử (NS-01, 02, 05, 08, 18, 99) và dữ liệu thử khi go-live thật. Chủ chốt 08/12/2026: chưa khoá, chưa xoá vì còn dùng để test.
- [ ] In hướng dẫn A4 theo vai trò; buổi tập huấn cho quầy và lái xe.
- [ ] Bật 2FA tài khoản Vercel, Supabase (GitHub), Google.

## Phát sinh từ bước 3 (database)
- [ ] Chạy `supabase db dump --schema-only` trên production, đối chiếu với `0001_baseline.sql` (ghi chú trong SO_GHI_THAY_DOI.md). Chỉ sau đó mới `supabase migration repair --status applied 0001`.
- [ ] Danh sách 30 mã xe thật (mã trên GPS) — legacy đã xoá khỏi `index.html`; seed đang dùng "01"–"30" giả.
- [ ] Giới hạn thử sai mã kích hoạt: trigger `link_staff_on_signup` raise làm rollback nên không đếm được ở DB; đang dựa vào rate limit của Supabase Auth. Cần quyết có làm bộ đếm riêng (Server Action) hay không.
- [ ] Giám đốc / kế toán phải đăng ký MFA TOTP trước khi dùng các quyền nhạy cảm (settings.roles, pricing.edit, report.export…).

## Phát sinh từ bước 4 (khung giao diện)
- [ ] Chụp màn hình bản cũ (`docs/legacy/index.html`, 1440px và 375px) đặt cạnh bản mới cho: khung có sidebar, màn lái xe, màn CTV (AGENTS 36). Chưa so bằng mắt được ở bước này.
- [ ] Cho quầy bán vé / lái xe / CTV duyệt: mục sidebar mỗi vai trò thấy (bảng quyền → mục nằm trong `src/features/shell/domain/nav.ts`).
- [ ] Chốt tên hiển thị vai trò (`ROLE_LABEL`): legacy gộp vai trò DB thành 5 nhãn, bản mới hiện đúng vai trò thật.

## Phát sinh từ M02/M03 (Bán nhanh, vé)
- [ ] Nhập tài khoản nhận chuyển khoản mặc định (bảng `app_settings`: `bank_code`, `bank_acc`, `bank_name`) — màn nhập là M13; tới lúc đó nhờ chạy SQL. Chưa có thì QR báo "chưa cài tài khoản".
- [ ] Chốt cách đối chiếu tiền chuyển khoản: QR dùng nội dung `HT-XXXXXX` (không phải mã đơn). Hoặc làm "giữ mã đơn" trước khi hiện QR (tốn 1 số thứ tự nếu khách không chuyển).
- [ ] In thử vé trên máy in 80mm thật, đặt cạnh vé legacy (nghiệm thu M03).
- [ ] Ghi chú nền tảng: project Supabase mới không tự cấp quyền bảng; mọi bảng/hàm mới phải kèm `grant` tường minh (đã thêm `0007`).

## Phát sinh từ M05 (Lái xe & Hàng lượt)
- [ ] Thử trên điện thoại thật (Android Chrome + iPhone Safari): vào ca → nhận xe → điểm danh ở bãi → có khách → chuông/rung → đón → chụp ảnh → trả. Chưa thử được camera/GPS/chuông trong môi trường dev.
- [ ] Xác nhận toạ độ bãi Thái Hòa (đang dùng toạ độ trong legacy: 16.4693, 107.5777, bán kính 250 m; đổi ở bảng `app_settings`, màn sửa là M13).
- [ ] Logo công ty để làm icon cài app (`public/icon.svg` đang là biểu tượng tạm).
- [ ] Quyết thời điểm cắt chuyển: gỡ policy ghi trực tiếp `driver_status` (`ds_insert`, `ds_update`) để bắt buộc đi qua RPC — từ đó điểm danh từ xa mới bị chặn tuyệt đối. Làm khi tắt legacy cho lái xe.
- [ ] Máy dev của tôi hiện không có đường IPv6 tới `db.<ref>.supabase.co`; kết nối trực tiếp DB đang qua pooler IPv4 (`aws-1-ap-northeast-1`). Vercel không bị ảnh hưởng. Cân nhắc dùng Session pooler string trong `.env.local`.
- [ ] Kiểm tra vị trí điểm danh đang TẮT (`depot_check = off`). Quyết định bật lại hay bỏ hẳn trước go-live (bật: `update app_settings set value='on' where key='depot_check'`).

## Chống gian lận bù giờ (đợt B — đã làm 04/12/2026)
- [x] Số khiếu nại in trên vé đã nhập vào `app_settings.complaint_phone` trên Supabase cloud (không nằm trong code/migration). Máy dev / môi trường mới phải tự nhập lại; màn Cài đặt (M13) sẽ có ô sửa. Để trống thì vé bỏ phần số.
- [x] Mức quầy tự miễn 50.000đ/chuyến lưu ở `app_settings.waive_limit_counter` (đổi bằng migration cho tới khi có M13).
- [ ] **M09 (chốt ca) phải gọi `public.unresolved_trips(ngày)`** và từ chối chốt khi `waive_pending > 0` (còn đề nghị miễn chưa duyệt) hoặc `running > 0`. Hàm đã có và đã test; chưa có màn chốt ca để gắn.
- [ ] In lại vé (QR + dòng khiếu nại) trên máy in thật 80mm, quét thử QR bằng điện thoại khách: chỉnh cỡ nếu khó quét.
- [ ] Địa chỉ trang công khai `/ve/<mã>` lấy theo tên miền đang chạy (host của yêu cầu). Khi gắn tên miền chính thức, vé in sau đó tự dùng tên miền mới; vé đã in giữ tên miền cũ nên không được tắt tên miền cũ.
- Nếu muốn so giờ ảnh với giờ xe thật về bãi: cần GPS xe (M08).

## M07 đợt 2 (Bán vé)
- [ ] Quyết định có cấp `ticket.cancel` cho Quầy bán vé không (hiện chỉ Giám đốc hủy được). Nếu cấp, nên kèm giới hạn: đơn đã thu tiền thì chỉ Giám đốc / Kế toán.
- [ ] Hủy đơn đã thu tiền: hệ thống chỉ cảnh báo và ghi nhật ký, chưa có phiếu hoàn tiền (thuộc M09).
- [ ] Thử trên máy thật: hộp "Tạo khách hàng & xuất vé" (biểu mẫu bán trong hộp thoại) trên điện thoại.
- [ ] Ảnh vé lúc đón: thử trên iPhone / Android / Zalo thật; dặn lái xe đưa VÉ vào khung hình, rõ mã. Hiện hệ thống chỉ bắt buộc có ảnh, chưa tự đọc mã vé (cần OCR / Gemini nếu muốn tự đối chiếu — nằm ngoài M07).
- [ ] Quy tắc xử lý khi lái xe báo không chụp được ảnh vé (hết pin, hỏng camera): hiện KHÔNG có đường vòng; điều hành cần quy trình thay thế.

## Phát sinh từ M09–M13 (cập nhật 05/12/2026)
- Chủ xác nhận 08/12/2026: CRM chưa triển khai cho nhân viên. Bản mới dùng database riêng, không chạy song song chung dữ liệu với legacy, nên việc "cắt chuyển" bên dưới làm được trước go-live.
- [ ] **Cắt chuyển khỏi legacy (bắt buộc trước khi tắt bản cũ)** — các đường ghi trực tiếp còn mở vì legacy còn dùng, đi vòng qua RPC/MFA/lý do của bản mới:
  - bảng `expenses` còn `insert/update/delete` trực tiếp (giám đốc xoá cứng được, không qua `expense_delete`);
  - bảng `app_settings` còn `insert/update` trực tiếp cho giám đốc / kế toán (đổi tài khoản ngân hàng, cấu hình không cần MFA);
  - bảng `attendance` còn `delete` cho giám đốc;
  - policy `upd_orders` còn mở nhưng `orders_guard` khoá các cột tiền.
  Khi tắt legacy: `revoke insert, update, delete` trên các bảng này cho `authenticated` (kèm migration + test).
- [ ] Giám đốc (chủ đã đăng ký 08/12/2026 tại `/xac-thuc`), kế toán (còn thiếu) đăng ký MFA TOTP trước khi dùng: mở lại ca, xuất báo cáo / CTV, đổi phân quyền, sửa giá, xem mã kích hoạt, đổi tài khoản ngân hàng.
- [ ] Nhập tài khoản ngân hàng BIDV công ty (mặc định) + BIDV cá nhân ở Cài đặt → Tài khoản ngân hàng (người dùng tự nhập số, MFA).
- [ ] Xác nhận chuyển khoản tự động chưa có: đơn bán ra mặc định đã thu; kế toán đối chiếu sao kê khi chốt ca.
- [x] Cấp lại mật khẩu (chủ duyệt 08/12/2026): Nhân sự → "Cấp lại mật khẩu". Chủ chỉ có 1 tài khoản giám đốc nên chưa ai cấp lại được cho chủ: cần thêm một người có quyền, hoặc xoá tài khoản trên Supabase dashboard.
- [x] Đổi khoá bí mật Supabase (08/12/2026): tạo `crm_moi`, xoá khoá `default` đã lộ; kích hoạt NS-99 trên production thành công. Biến trên Vercel do tích hợp Supabase tự đồng bộ.
- [ ] `.env.local` trên máy dev còn khoá cũ (đã chết): chép khoá mới khi cần chạy kích hoạt ở máy dev.
- [ ] "Ước tính phút gói T06–T08" và "quầy mặc định" (spec M13) chưa nối vào code vì chưa có chỗ dùng.
- [ ] Best Seller 200k/tháng, lịch ca CTV G1/G2, điểm danh CTV: chờ duyệt đợt làm.
- [ ] Kiểm tay trên trình duyệt thật: nút Điểm danh (định vị), xuất CSV, mã kích hoạt xem 1 lần, in phiếu chi `/in/phieu-chi/...`, QR xem thử.
- [ ] Chụp ảnh các màn mới (Đối soát, CTV, Nhân sự, Tổng quan, Cài đặt) đặt cạnh legacy (AGENTS 36).

## Câu hỏi chờ chủ quyết (sau rà soát độc lập, 05/12/2026)
- Đã xong 08/12/2026 (0042): SĐT khách không đọc thẳng được, bỏ `orders` khỏi realtime, vé in che số, `change_log` chỉ xem qua màn đã che.
- Nhóm 2 (hủy/hoàn tất/INSERT đơn bằng PATCH, lái xe hoàn tất cả đoàn) và nhóm 3 (app_settings, tiền GĐ/KT không MFA, ghi thẳng driver_status, tiền dọc đường vào chốt ca, chốt ca lệch): chờ ngày cắt legacy.
- Kiểm ảnh trả khách tồn tại trong Storage, `lead_create` lộ mã CTV, "đơn quên bấm" miễn 100%, `search_path` hàm legacy (L1), `next_order_code` thiếu assert_perm (L2, legacy còn gọi).
- Playwright e2e cần project Supabase test.
- [ ] Thử trên điện thoại thật: quét QR trên vé giấy (Android và iPhone), quầy "Cho xe chạy", lái xe thu bù giờ, kế toán bấm "Đã nhận".
- [ ] Đợt 2 chống gian lận: đối chiếu GPS (xe chạy không có chuyến, quét trễ).
- [ ] BẬT LẠI xác thực 2 lớp trước khi giao cho nhân viên dùng thật (đang tắt từ 09/12/2026).
