# AGENTS.md – Luật bắt buộc khi phát triển CRM Xe Điện Hoàng Thành

Dành cho mọi người viết code trong repo, kể cả AI coding agent. Vi phạm bất kỳ luật nào là lý do từ chối PR.

## Kiến trúc
1. Route mỏng. `src/app/**` chỉ ghép layout, gọi hàm đọc của feature và render. Không query hay logic nghiệp vụ trong page.tsx.
2. Feature độc lập trong `src/features/<feature>/`. Feature khác chỉ import qua `src/features/<feature>/index.ts`.
3. Domain thuần: `features/*/domain/**` không import next, react, @supabase/*. Test bằng Vitest không mock.
4. Ghi dữ liệu qua một cửa: Server Action (`actions.ts`) → RPC Postgres. Client Component không bao giờ gọi `supabase.from(...).insert/update/delete`.
   NGOẠI LỆ DUY NHẤT: upload ảnh trả khách vào Storage (bucket riêng tư) từ trình duyệt lái xe, rồi gắn vào đơn bằng RPC.
5. Ranh giới tầng kiểm bằng dependency-cruiser trong `pnpm lint` và CI.

## Bảo mật
6. Quyền kiểm hai lần: Server Action gọi `requirePermission()`; RPC gọi `private.assert_perm(...)` dòng đầu. Ẩn nút không phải bảo mật.
7. Quyền không suy từ email / SĐT / tên. Lấy từ bảng quyền hiệu lực qua `my_access()`. Không xác định được → TỪ CHỐI.
8. Secret key chỉ ở `src/lib/supabase/admin.ts` (`server-only`), chỉ dùng tạo/khoá tài khoản. Không ghi bảng nghiệp vụ bằng service role.
9. Không để SĐT khách, toạ độ, số tài khoản trong URL, log, Sentry, cache service worker, bundle client. Tìm "3 số cuối SĐT" gửi qua Server Action.
10. Không hardcode SĐT, mật khẩu, mã kích hoạt, khoá API (GoTrack, Gemini, Supabase secret) trong code/test/seed/README.
11. Bảng mới = bật RLS + policy trong cùng migration. SECURITY DEFINER: `set search_path = ''` + tên đầy đủ (`public.orders`). Hàm nội bộ ở schema `private`.
12. Xác thực server dùng `supabase.auth.getClaims()`, không `getSession()` để phân quyền.
13. SĐT khách chỉ đọc qua RPC có che (`090****101`), kiểm quyền, giới hạn tần suất, audit. **Ngoại lệ chủ chốt 04/12/2026:** lái xe chỉ xem được SĐT của đơn mình ĐANG GIỮ (tới lượt / đang chạy) qua `driver_customer_phone()`: mỗi lần xem giới hạn tần suất + `change_log` `PHONE_VIEW`, xong chuyến còn xem được thêm 2 NGÀY (chủ chốt 05/12/2026), quá hạn hết xem; không đưa vào danh sách, realtime, URL, log, cache. **Ngoại lệ chủ chốt 09/12/2026:** vé / phiếu thu in đủ SĐT khách qua `order_receipt_phones()` (quyền `ticket.view`, ghi `PHONE_VIEW`, quá 200 vé/giờ/người thì trả số che); các màn hình khác vẫn che. **Ngoại lệ chủ chốt 10/12/2026:** lái xe xem danh sách khách đang chờ xe (`driver_waiting()`, SĐT che) và bấm xem đủ số của vé còn chờ qua `driver_waiting_phone()` (giới hạn tần suất + `PHONE_VIEW`).
14. Audit nằm TRONG RPC/trigger (bảng `change_log` hiện có, trigger tự ghi trước/sau). App không gọi hàm log qua API.
15. Thao tác nhạy cảm (xuất Excel toàn bộ, đổi quyền, sửa tiền sau khi chốt, xem đầy đủ SĐT hàng loạt) bắt buộc MFA (AAL2) + lý do + giới hạn dòng + audit.

## TIỀN — luật riêng của dự án (không được nới lỏng so với legacy/sql/16–20)
16. **Mọi số tiền do máy chủ tính.** Client chỉ gửi lựa chọn (gói, số khách, cách trả). Giá = `routes.price × số xe`; số xe = `ceil(số khách / 7)`.
17. **Bù giờ** = `ceil(price / duration_min × số phút quá × số xe / 1000) × 1000`; phút quá = `ceil(now − started_at) − duration_min` (giờ MÁY CHỦ). Gói không có `duration_min` thì không bù giờ. Quầy được giảm/miễn trong trần máy chủ tính (có lý do); lái xe không tự miễn.
18. **Hoa hồng CTV** = số xe × `staff.commission_per_car` của CTV, máy chủ chốt khi đơn Hoàn tất.
19. `started_at`, `ended_at`, `created_at`, `created_by` do máy chủ ghi. Đơn đã "đã thu" không quay về "chưa thu"; đơn Hoàn tất/Hủy không mở lại; chỉ Giám đốc/Kế toán đổi đối soát và sửa tiền (có MFA + lý do).
20. Vé/phiếu thu chỉ in SAU khi máy chủ lưu thành công. Mã đơn do máy chủ cấp (sequence theo ngày), không sinh ở client.
21. Một xe không chạy 2 đơn cùng lúc; một vé chỉ một xe nhận (khoá advisory). **Chủ chốt 10/12/2026:** mỗi xe một vé (đoàn N khách → `ceil(N/7)` vé), lái xe tự thống nhất thứ tự và quét QR trên vé để nhận chuyến (`driver_start`), hệ thống không xếp lượt. Mọi kiểm tra này nằm ở DB, không chỉ ở UI.

## Dữ liệu
22. Schema chỉ đổi bằng migration trong `supabase/migrations/`. Không sửa migration đã chạy production. Không sửa schema trên dashboard production.
23. Migration tương thích ngược: thêm trước, bỏ sau. Migration chạy trước, app deploy sau. Bản cũ (legacy) phải chạy được song song trong suốt giai đoạn chuyển.
24. Permission key khai báo ở bảng `permissions` và `src/shared/auth/permission-keys.ts`, phải khớp (CI test).
25. Số liệu dẫn xuất (tiền, số chuyến, hoa hồng, trạng thái đoàn) do trigger/RPC tính. Không dùng `UPDATE OF <cột>` với cột do trigger BEFORE khác tính.
26. Mọi RPC code gọi phải tồn tại trong migration (CI kiểm).
27. Không xoá cứng đơn, khách, nhân viên, xe: dùng `status` / `active`. Xe ngừng = `status 'Ngừng'`.
28. Thời gian `timestamptz` UTC; hiển thị qua MỘT helper `formatDateTime` (Intl, timeZone `Asia/Ho_Chi_Minh`). "Hôm nay" luôn tính theo giờ Việt Nam ở máy chủ (`(now() at time zone 'Asia/Ho_Chi_Minh')::date`). Không in ISO thô.
29. SĐT chuẩn hoá một hàm duy nhất cả client lẫn DB: bỏ ký tự không phải số, `84…` → `0…`.
30. Dữ liệu đã che (có `*`) không bao giờ gửi ngược lên server; form gửi id.

## Chất lượng
31. Zod dùng chung cho form và Server Action; Postgres có CHECK tương ứng.
32. Server Action trả `ActionResult<T>`, không throw ra client; mã lỗi map theo mã Postgres; câu chữ tiếng Việt cụ thể (vd "Xe 71 vừa được giao cho đơn khác, chọn xe khác").
33. Không `confirm()`/`prompt()`/`alert()`; dùng dialog có ô lý do cho thao tác không hoàn tác.
34. Không `any`. Type sinh từ DB (`pnpm db:types`), CI kiểm không lệch.
35. Mỗi PR: `pnpm lint`, `typecheck`, `test`, `supabase test db` xanh. Thêm quyền/policy = thêm test pgTAP cho phép + từ chối.
36. **Giao diện giống legacy** (03_GIAO_DIEN.md). PR đổi giao diện phải kèm ảnh chụp đặt cạnh màn hình tương ứng của legacy.
37. Không commit `.next`, `node_modules`, thư mục công cụ nặng, file chứa bí mật.

## Lệnh hay dùng
pnpm dev | pnpm supabase start | pnpm supabase db reset | pnpm supabase migration new <ten>
pnpm db:types | pnpm test | pnpm supabase test db | pnpm e2e | pnpm lint | pnpm typecheck
