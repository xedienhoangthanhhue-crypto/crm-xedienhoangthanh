-- Cấp quyền quản trị CRM cho Thầy Hoàng Kim Toản (NS-02), giữ chức danh Cố vấn Giám đốc
update staff set role = 'giam_doc' where code = 'NS-02';
select code, full_name, job_title, role from staff where code in ('NS-01','NS-02','NS-03');
