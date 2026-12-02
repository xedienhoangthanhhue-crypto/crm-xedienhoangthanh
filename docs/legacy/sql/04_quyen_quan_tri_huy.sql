-- Cấp quyền quản trị CRM cho Lê Văn Huy (NS-03), giữ chức danh Trưởng nhóm Kinh doanh
update staff set role = 'giam_doc' where code = 'NS-03';
select code, full_name, job_title, role from staff where code in ('NS-01','NS-03');
