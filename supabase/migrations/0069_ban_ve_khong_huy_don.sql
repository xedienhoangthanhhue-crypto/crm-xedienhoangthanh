-- 0069: vé đã bán thì quầy KHÔNG hủy đơn (chủ chốt 13/12/2026: khách mua vé xong 1–2 phút là lên xe).
-- Gỡ quyền ticket.cancel khỏi vai trò Bán vé. Giám đốc vẫn hủy được khi bán nhầm (có lý do, hoàn 100%, ghi nhật ký).
-- Bán nhầm gói / số khách: quầy vẫn dùng "Đổi gói / số khách" (ticket.change) khi xe chưa chạy.
delete from public.role_permissions where role_key = 'ban_ve' and perm_key = 'ticket.cancel';
