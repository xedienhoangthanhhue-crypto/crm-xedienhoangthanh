-- Màn hình tivi: người chưa đăng nhập xem được, nhưng chỉ có 3 số cuối SĐT, không tên / mã đơn.
begin;
select no_plan();
insert into public.routes (code, name, route_group, duration_min, price) values ('TV1', 'Gói TV', 'Nhóm 1', 60, 300000);
insert into public.orders (code, route_code, guests, vehicles_needed, amount, status, customer_name, customer_phone, paid, payment_method, counter)
  values ('HD-990112-0001', 'TV1', 2, 1, 300000, 'Chờ điều xe', 'Nguyễn Văn Bí Mật', '0905123456', true, 'Tiền mặt', 'Cửa Hiển Nhơn');
insert into public.waitlist (day, seq, customer_name, phone, guests, status, is_foreign) values ((now() at time zone 'Asia/Ho_Chi_Minh')::date, 1, 'Khách Áo Đỏ', null, 9, 'cho', true);
set local role anon;
select lives_ok($$select public.tv_board()$$, 'Chưa đăng nhập vẫn xem được màn tivi');
select ok((public.tv_board() -> 'tickets') @> '[{"last3": "456"}]', 'Chỉ có 3 số cuối SĐT');
select ok((public.tv_board() -> 'tickets') @> '[{"mask": "090****3456"}]', 'SĐT tivi che 3 số giữa, giống các màn khác (3 đầu + **** + 4 cuối)');
select ok(public.tv_board()::text not like '%0905123456%' and public.tv_board()::text not like '%Bí Mật%' and public.tv_board()::text not like '%HD-990112%',
  'Không lộ SĐT đủ, tên khách, mã đơn');
select ok((public.tv_board() -> 'running') is not null, 'Có danh sách xe đang chạy');
select throws_ok($$select * from public.waitlist$$, '42501', null, 'Anon không đọc thẳng bảng hàng chờ');
select ok((public.tv_board() -> 'waitlist') @> '[{"name": "Khách Áo Đỏ"}]', 'Tivi hiện tên khách đăng ký chờ');
reset role;
select * from finish();
rollback;
