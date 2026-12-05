-- Chủ chốt 05/12/2026: quầy vé (ban_ve) được hủy đơn chưa chạy và hoàn tiền 100% (ticket.cancel).
-- Mọi lần hủy / hoàn đã ghi change_log + order_adjustments; vé giấy cũ tra bằng QR sẽ hiện "ĐÃ HỦY".
insert into public.role_permissions (role_key, perm_key) values ('ban_ve', 'ticket.cancel') on conflict do nothing;
