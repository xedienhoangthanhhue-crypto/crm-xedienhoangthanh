-- Chặn dò mã kích hoạt: sai 5 lần/30 phút thì khoá theo SĐT.
begin;
select no_plan();

set local role anon;
select is(public.activation_check('0959111222'), true, 'Chưa sai lần nào thì cho thử');
select public.activation_fail('0959111222');
select public.activation_fail('84959111222');
select public.activation_fail('+84 959 111 222');
select public.activation_fail('0959111222');
select is(public.activation_check('0959111222'), true, 'Sai 4 lần vẫn cho thử');
select public.activation_fail('0959111222');
select is(public.activation_check('0959111222'), false, 'Sai 5 lần (kể cả viết 84…/+84) thì bị chặn');
select is(public.activation_check('0959333444'), true, 'SĐT khác không bị ảnh hưởng');
reset role;

select * from finish();
rollback;
