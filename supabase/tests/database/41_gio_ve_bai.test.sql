-- Giờ dự kiến về bãi theo điểm trả khách: Chương Đức 5p, Hòa Bình / Kiến Trung 10p, Nguyễn Hoàng 15p.
begin;
select no_plan();

select is((select value from public.app_settings where key = 'dropoff_return_min'), 'Chương Đức=5|Hòa Bình=10|Kiến Trung=10|Nguyễn Hoàng=15', 'Có bảng thời gian về bãi');
select ok((select position('Nguyễn Hoàng' in value) > 0 from public.app_settings where key = 'dropoff_places'), 'Nguyễn Hoàng là điểm trả');
select is(private.return_eta_suffix('Thái Hòa'), '', 'Điểm không có thời gian → không hiện giờ về');
select is(private.return_eta_suffix(null), '', 'Không có điểm trả → rỗng');
select ok(private.return_eta_suffix('Chương Đức') ~ '^ · về bãi [0-9][0-9]:[0-9][0-9]$', 'Chương Đức có giờ về');
select is(
  to_timestamp('2000-01-01 ' || substr(private.return_eta_suffix('Nguyễn Hoàng'), 11), 'YYYY-MM-DD HH24:MI') - to_timestamp('2000-01-01 ' || substr(private.return_eta_suffix('Chương Đức'), 11), 'YYYY-MM-DD HH24:MI'),
  interval '10 minutes', 'Nguyễn Hoàng (15p) lâu hơn Chương Đức (5p) 10 phút');
select is(substr(private.return_eta_suffix('Chương Đức · Hòa Bình'), 1, 20), substr(private.return_eta_suffix('Hòa Bình'), 1, 20), 'Đoàn trả nhiều điểm: lấy điểm lâu nhất');

select * from finish();
rollback;
