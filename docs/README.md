# Bộ tài liệu cho Claude Code — CRM Xe Điện Hoàng Thành (bản Next.js)

Mục tiêu: xây lại CRM nội bộ hiện có (1 file `index.html` + Supabase) thành ứng dụng **Next.js + Supabase + Vercel** chuẩn, chia phân hệ, có kiểm thử — **giữ nguyên giao diện và nghiệp vụ đang dùng**, chuyển dần từng nhóm người dùng, không ngày nào dừng bán vé.

Kế thừa từ `CRM_PROMPT_PACK_GENERIC.md` (luật chung) + toàn bộ nghiệp vụ, luật tiền và bài học thực tế của hệ thống hiện tại.

## Thứ tự dùng (mỗi bước = 1 phiên Claude Code, nghiệm thu xong mới sang bước sau)

| Bước | File | Việc |
|---|---|---|
| 0 | `00_BOI_CANH.md` | Dán cho Claude Code đọc trước tiên |
| 1 | `AGENTS.md` | Chép vào gốc repo mới — luật bắt buộc |
| 2 | `01_HA_TANG.md` | Dựng khung repo, tooling, CI, trang đăng nhập |
| 3 | `02_DATABASE_PHAN_QUYEN.md` | Migration gốc từ SQL hiện tại + phân quyền |
| 4 | `03_GIAO_DIEN.md` | Bộ giao diện giống hệt bản hiện tại (làm trước module) |
| 5 | `modules/M01…M13` | Từng module, đúng thứ tự trong `modules/00_THU_TU.md` |
| 6 | `04_KIEM_THU_CI.md` | Kiểm thử + CI (áp dụng song song từ bước 3) |
| 7 | `05_HIEU_NANG.md` | Ngân sách hiệu năng (29 điện thoại 4G) |
| 8 | `06_TRIEN_KHAI_CHUYEN_DOI.md` | Môi trường, chuyển dữ liệu, chuyển người dùng từng đợt |
| 9 | `07_RA_SOAT_GO_LIVE.md` | Rà soát độc lập trước khi tắt bản cũ |

Luôn kèm: `PHU_LUC_LOI_DA_GAP.md` (lỗi thật đã gặp, cấm lặp lại) và `HUMAN_TODO.md` (việc người phải quyết).

## Thư mục `legacy/` — NGUỒN SỰ THẬT
- `legacy/index.html`: CRM đang chạy (SĐT nhân viên đã che). **Mọi màn hình mới phải giống màn hình tương ứng ở đây** (màu, chữ, bố cục, câu chữ, nút).
- `legacy/sql/01 → 20`: cấu trúc + luật máy chủ đang chạy trên production. `98` mô phỏng giờ cao điểm, `99` bộ tự kiểm tra 13 mục — phải chuyển thành test pgTAP.
- `legacy/api/gps.js`: máy chủ GPS (GoTrack).
- Khi tài liệu và `legacy/` mâu thuẫn về **giao diện** → theo `legacy/`. Về **bảo mật / luật tiền** → theo tài liệu (bản mới chặt hơn).

## Không đưa vào repo
Mã kích hoạt, SĐT thật, mã API GPS, khóa Gemini, mật khẩu. Các file `API.docx`, `02b_seed_va_ma_kich_hoat.sql` KHÔNG được chép vào repo.
