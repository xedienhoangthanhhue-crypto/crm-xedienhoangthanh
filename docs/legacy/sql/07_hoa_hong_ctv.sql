-- =====================================================================
-- HOA HỒNG CTV: tính theo số xe, mặc định 5.000đ / xe (sửa được từng người)
-- =====================================================================
alter table staff  add column if not exists commission_per_car int not null default 5000;
alter table orders add column if not exists ctv_commission int not null default 0;  -- chốt khi hoàn tất chuyến
grant select (commission_per_car) on staff to authenticated;
