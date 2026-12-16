-- 0096: người trong app_settings.att_no_late không bị tính đi trễ.
begin;
select no_plan();
insert into public.app_settings (key, value) values ('att_no_late', 'XX-1, XX-2') on conflict (key) do update set value = 'XX-1, XX-2';
select is(private.att_no_late('XX-1'), true, 'XX-1 không tính đi trễ');
select is(private.att_no_late('XX-2'), true, 'XX-2 (có dấu cách) không tính đi trễ');
select is(private.att_no_late('XX-3'), false, 'Người ngoài danh sách vẫn tính đi trễ');
select is(private.att_no_late(null), false, 'Mã rỗng không được miễn');
select is(private.att_no_late(''), false, 'Mã rỗng chuỗi không được miễn');
select * from finish();
rollback;
