import type { ModuleGuide } from '../types'
import { SHOTS } from './shots'

export const modules: ModuleGuide[] = [
  {
    id: 'ban-nhanh',
    title: 'Bán nhanh (Quầy)',
    route: '/ban-nhanh',
    iconName: 'ticket',
    summary: 'Bán một vé trong vài chạm, kèm danh sách xe đang chạy và khách đang chờ xe.',
    rolesInvolved: ['Bán vé', 'Điều hành', 'Giám đốc'],
    features: [
      {
        name: 'Bán vé',
        description: 'Chọn số khách, gói, cách trả.',
        howTo: [
          "Chọn '📍 Quầy' đúng quầy mình.",
          'Nhập số khách.',
          'Chọn gói (phím 1–8).',
          "Khách CTV: gõ 3 số cuối SĐT ở ô '🙋 Khách CTV'.",
          "Chọn '💵 Tiền mặt' hoặc '🏦 Chuyển khoản' rồi bấm 'BÁN' (Enter).",
        ],
        tips: 'Đoàn trên 7 khách ra nhiều vé (mỗi xe một vé), máy in hết một lượt. Lái xe quét QR trên vé để nhận chuyến.',
        shots: [SHOTS.qvChonGoi],
      },
      {
        name: 'Khách CTV giữ chỗ',
        description: 'Gắn đơn đúng cộng tác viên.',
        howTo: [
          "Ô '🙋 Khách CTV': gõ 3 số cuối SĐT.",
          "Bấm 'Dùng' đúng khách.",
          "Không phải khách đó: bấm 'Bỏ'.",
        ],
      },
      {
        name: 'Xe đang chạy · Đang chờ xe',
        description: 'Nhìn nhanh xe còn bao lâu, đơn nào chưa thu tiền.',
        howTo: [
          "'⚠ quá N′' là chuyến đã quá giờ.",
          "'💰 Lái xe đang giữ tiền' là khách dọc đường chưa nộp.",
          "'📍 Xem xe ở đâu' mở bản đồ GPS (người có quyền).",
        ],
      },
    ],
    faq: [
      {
        q: 'Vì sao bán xong không thấy tên lái xe?',
        a: 'Lái xe tự thống nhất thứ tự với nhau rồi quét QR trên vé để nhận chuyến. Quét xong tên lái xe và số xe hiện trên vé.',
      },
      {
        q: 'Mất mạng lúc bán thì sao?',
        a: "Nếu báo 'CHƯA LƯU ĐƯỢC VÉ' thì chưa có đơn, chưa in vé. Có mạng bấm BÁN lại.",
      },
      {
        q: 'Chưa thấy mã QR chuyển khoản?',
        a: "Chưa cài tài khoản nhận tiền. Người có quyền vào 'Cài đặt → Tài khoản ngân hàng'.",
      },
    ],
  },
  {
    id: 'ban-ve',
    title: '2. Bán vé (danh sách đơn)',
    route: '/ban-ve',
    iconName: 'ticket',
    summary: 'Tra cứu, in lại, đổi, hủy đơn và đối chiếu ảnh.',
    rolesInvolved: ['Bán vé', 'Điều hành', 'Kế toán', 'Kinh doanh', 'Giám đốc'],
    features: [
      {
        name: 'Tra đơn',
        description: 'Tìm theo SĐT, tên, mã đơn; lọc ngày, nguồn, CTV.',
        howTo: [
          "Gõ 3 số cuối, cả số, tên khách hoặc mã đơn rồi bấm 'Tra'.",
          "Bấm 'Bỏ tra' / 'Xóa lọc' để quay lại.",
        ],
        tips: 'Tra cứu trong 30 ngày gần nhất.',
        shots: [SHOTS.bvTraDon],
      },
      {
        name: 'In vé / tạo đơn',
        description: 'In lại vé hoặc bán thêm ngay trong màn.',
        howTo: [
          "Bấm '🖨️ In vé' ở dòng đơn.",
          "Đơn có bù giờ đã thu: bấm '🖨️ In vé bù giờ' ở khung xanh của đơn.",
          "Bán mới: '➕ Tạo khách hàng & xuất vé'.",
        ],
        shots: [SHOTS.bvInTao],
      },
      {
        name: 'Đổi gói, hủy đơn',
        description: "Chỉ khi đơn còn 'Chờ điều xe'.",
        howTo: [
          "'✎ Đổi gói / số khách' → 'Lý do đổi' → 'Lưu thay đổi'.",
          "Bán nhầm: dùng 'Đổi gói / số khách'. Chỉ Giám đốc mới hủy được đơn.",
        ],
        tips: 'Giám đốc hủy đơn đã thu thì hoàn 100% và ghi nhận ở Đối soát.',
        shots: [SHOTS.bvDoiHuy],
      },
      {
        name: 'Ảnh vé và ảnh trả khách',
        description: 'Bằng chứng khi khách khiếu nại.',
        howTo: [
          "Bấm '📷 Ảnh vé & ảnh trả khách' ở đơn.",
          "Xem cả ngày ở '📷 Kho ảnh trả khách': ảnh hiện sẵn, bấm vào ảnh để xem lớn.",
        ],
        tips: 'Phải đăng nhập CRM mới mở được ảnh.',
        shots: [SHOTS.bvAnh],
      },
    ],
    faq: [
      {
        q: 'Sao không thấy nút hủy?',
        a: 'Đơn đã chạy / Hoàn tất / Hủy, hoặc tài khoản không có quyền hủy (chỉ quầy vé và giám đốc).',
      },
      { q: 'Báo “Ca ngày … đã chốt”?', a: 'Đơn thuộc ca đã chốt. Nhờ kế toán mở lại ca nếu thật sự cần.' },
    ],
  },
  {
    id: 'dieu-xe',
    title: '3. Điều xe',
    route: '/dieu-xe',
    iconName: 'bus',
    summary: 'Hàng khách chờ, xe đang chạy, hoàn tất chuyến, bù giờ và đối chiếu giữa hai quầy.',
    rolesInvolved: ['Bán vé', 'Điều hành', 'Giám đốc'],
    features: [
      {
        name: 'Cho xe chạy khi không quét được',
        description: 'Lái xe tự nhận chuyến bằng QR; quầy chỉ can thiệp khi vé hỏng.',
        howTo: [
          "Bấm 'Lái xe không quét được vé? Cho xe chạy', chọn lái xe, ghi lý do rồi bấm 'Cho xe chạy'.",
        ],
        shots: [SHOTS.dxKhongQuet],
      },
      {
        name: 'Hoàn tất chuyến',
        description:
          'Khi xe đã trả khách mà lái xe quên bấm (chỉ điều hành / giám đốc; quầy vé không bấm được).',
        howTo: [
          "Bấm '✓ Hoàn tất chuyến & Trả xe'.",
          'Kiểm số phút quá và tiền bù giờ máy tính.',
          'Xác nhận.',
        ],
        tips: "Có '📷 Đã có ảnh' thì giờ tính đến lúc lái xe gửi ảnh, bấm trễ không làm tiền thay đổi. Chuyến không quá giờ thì bấm là xong ngay.",
        shots: [SHOTS.dxDangChay],
      },
      {
        name: 'Bảng tin và đối chiếu bù giờ',
        description: 'Ai đón, trả, miễn, vì sao.',
        howTo: [
          "'📋 Bảng tin chuyến hôm nay': xem đã quét vé hay chạy không quét.",
          "'⏱ Bù giờ — đối chiếu giữa 2 quầy': chọn ngày.",
          "'🕵️ Miễn bù giờ theo người' (người xem được báo cáo).",
        ],
        tips: 'Người miễn từ 3 chuyến và từ 40% số chuyến quá giờ bị tô đỏ.',
        shots: [SHOTS.dxBangTin],
      },
    ],
    faq: [{ q: 'Khách chờ lâu chưa ai đón?', a: 'Khách chờ từ 10 phút tô đỏ. Nhắc lái xe trong nhóm Zalo.' }],
  },
  {
    id: 'lai-xe',
    title: 'Lái xe & Hàng lượt',
    route: '/lai-xe',
    iconName: 'steering',
    summary: 'Màn điện thoại của lái xe: ca, nhận xe, khách chờ, quét QR nhận chuyến, trả khách.',
    rolesInvolved: ['Lái xe', 'Tổ trưởng', 'Điều hành', 'Bán vé', 'Giám đốc'],
    features: [
      {
        name: 'Ca lái',
        description: 'Vào ca và nhận xe (xem SOP-LX-01), nghỉ giữa ca, ra ca.',
        howTo: [
          "'☕ TẠM NGHỈ' khi nghỉ giữa ca, quay lại bấm '↩️ QUAY LẠI LÀM'.",
          "Hết ca: '📍 Điểm danh' → 'Ra ca' (xe tự về 'Đang sạc').",
        ],
        shots: [SHOTS.lxNghiTanCa],
      },
      {
        name: 'Chuyến đang giao',
        description: 'Quét vé, trả khách.',
        howTo: [
          "'📷 QUÉT QR TRÊN VÉ — NHẬN CHUYẾN'.",
          "'📷 CHỤP ẢNH ĐỂ TRẢ KHÁCH', xem lại rồi gửi ảnh.",
          'Khách trễ giờ: mời khách ra quầy vé trả tiền bù giờ, lái xe không thu.',
        ],
      },
      {
        name: 'Đổi xe',
        description: 'Đổi được cả lúc rảnh và lúc đang chở khách. Danh sách hiện đủ xe, ghi rõ ai đang giữ.',
        howTo: [
          "'🔁 Đổi xe' → chọn xe → chọn lý do → bấm đổi.",
          'Xe người khác đang giữ: hai người tự đổi xe cho nhau, nhớ báo trước. Xe đang chở khách thì không lấy được.',
          'Đổi giữa chuyến: giờ chạy vẫn tính từ lúc đầu. Xe hỏng chuyển sang Bảo trì, hết pin chuyển sang Đang sạc.',
        ],
      },
      {
        name: 'Xác nhận đổi xe, làm thay ca',
        description: 'Dành cho người có quyền. Thứ tự đón do lái xe tự thống nhất, hệ thống không xếp.',
        howTo: ["'Xác nhận' mục đổi xe, làm thay ca trong nhật ký."],
      },
    ],
    faq: [
      { q: 'Không nghe báo tới lượt?', a: 'Giữ app đang mở, bật tiếng điện thoại, không mở trong Zalo.' },
      {
        q: 'Camera không mở?',
        a: 'Cho phép trình duyệt dùng camera (biểu tượng khoá trên thanh địa chỉ), dùng Chrome hoặc Safari.',
      },
      {
        q: 'Báo “Chưa nhận xe”?',
        a: 'Nhận xe trước. Nếu xe cũ đã có người khác lấy sau khi tan ca thì chọn xe khác.',
      },
    ],
  },
  {
    id: 'doi-xe',
    title: '4. Đội xe',
    route: '/doi-xe',
    iconName: 'car',
    summary: 'Danh sách xe, pin, tài xế phụ trách, trạng thái và bảo dưỡng.',
    rolesInvolved: ['Điều hành', 'Kỹ thuật', 'Bán vé (xem)', 'Giám đốc'],
    features: [
      {
        name: 'Thêm và sửa xe',
        description: 'Từng xe hoặc nhập nhiều xe.',
        howTo: [
          "'+ Thêm xe' hoặc 'Sửa'.",
          "'Nhập nhiều xe': mỗi dòng “số hiệu, biển số, số chỗ”, tối đa 200 xe.",
          "'Tải danh sách (.csv)' để lưu ra máy.",
        ],
        tips: 'Nhập nhiều xe chỉ thêm xe mới, xe trùng số hiệu bị bỏ qua.',
      },
      {
        name: 'Đổi trạng thái',
        description: 'Sẵn sàng, Sạc pin, Bảo trì, Ngừng.',
        howTo: ["Bấm 'Sẵn sàng' / 'Sạc pin' / 'Bảo trì' trên thẻ xe.", "Bỏ xe: 'Ngừng xe' → 'Lý do ngừng'."],
        tips: 'Không ngừng được xe đang chạy hoặc đang có lái xe giữ.',
      },
    ],
    faq: [{ q: 'Xoá xe được không?', a: "Không xoá. Chuyển 'Ngừng' để giữ lịch sử chuyến." }],
  },
  {
    id: 'doi-soat',
    title: '5. Đối soát tiền',
    route: '/doi-soat',
    iconName: 'wallet',
    summary: 'Tổng thu trong ngày, đối soát, bù giờ chưa thu, hoàn tiền, chốt ca, phiếu chi.',
    rolesInvolved: ['Bán vé', 'Kế toán', 'Giám đốc'],
    features: [
      {
        name: 'Đối soát',
        description: 'Xác nhận tiền khớp đơn.',
        howTo: ['Chọn ngày, lọc.', "'Xác nhận khớp' hoặc 'Đối soát tất cả khoản chờ'."],
        shots: [SHOTS.ktGiaoDich],
        tips: 'Chỉ Kế toán và Giám đốc đối soát được.',
      },
      {
        name: 'Chốt ca',
        description: 'Hiện số theo máy, báo Khớp / Thiếu / Thừa.',
        howTo: [
          "Bấm 'Đếm tiền & chốt ca' ở đúng quầy, nhập tiền mặt và chuyển khoản đã đếm.",
          "Bấm 'Chốt ca'.",
        ],
        shots: [SHOTS.ktChotCa],
      },
      {
        name: 'Bù giờ và hoàn tiền',
        description: 'Các khoản còn treo.',
        howTo: [
          "'Hoàn tiền cho khách' → 'Đã hoàn'.",
          "'Tiền bù giờ chưa thu' → 'Thu tiền…' → chọn cách trả → xác nhận (ra hóa đơn ngay; đã xuất tay bên Viettel thì đừng bấm).",
        ],
        shots: [SHOTS.ktHoanTien],
      },
      {
        name: 'Phiếu chi',
        description: 'Ghi chi phí vận hành.',
        howTo: ["'🧾 Lập phiếu chi vận hành'.", 'Nhập người nhận và các món.', "'Lưu phiếu chi'."],
      },
    ],
    faq: [
      {
        q: 'Đơn không đối soát được?',
        a: 'Xem cột Trạng thái: chưa thu tiền, đã hủy, chờ duyệt miễn bù giờ hoặc chưa thu bù giờ.',
      },
      {
        q: 'Đã chốt ca rồi lại bán thêm vé?',
        a: 'Màn cảnh báo số theo máy đã đổi sau khi chốt. Báo kế toán xem lại.',
      },
    ],
  },
  {
    id: 'hang-cho',
    title: '7. Hàng chờ đăng ký',
    route: '/hang-cho',
    iconName: 'clock',
    summary: 'Khách đăng ký chờ khi hết xe, quầy gọi khi xe về. Đoàn nhiều xe tách thành từng ô, cùng màu.',
    rolesInvolved: ['Bán vé', 'Điều hành', 'Giám đốc'],
    features: [
      {
        name: 'Đăng ký chờ',
        description: 'Ghi SĐT, số xe, tên. Khách nước ngoài không cần SĐT.',
        howTo: [
          "Nhập số điện thoại (hoặc tick 'Khách nước ngoài').",
          'Bấm − / + chọn số xe (7 khách một xe), ghi tên khách.',
          "Bấm 'ĐĂNG KÝ CHỜ'.",
        ],
        tips: 'Khách CTV: gõ đủ SĐT, máy hiện CTV, tên, dịch vụ và điền sẵn số xe, tên.',
      },
      {
        name: 'Tra khách đứng thứ mấy',
        description: "Ô '🔎 Khách hỏi đứng thứ mấy?' ở đầu cột bên phải.",
        howTo: [
          'Gõ số thứ tự, 3 số cuối SĐT, số điện thoại hoặc tên.',
          'Đọc kết quả: thứ mấy, bao nhiêu khách và xe đứng trước.',
        ],
      },
      {
        name: 'Gọi, bán vé, bỏ qua, hủy',
        description: 'Mỗi ô một xe, thao tác riêng.',
        howTo: [
          "'📞 Gọi' khi xe về: giữ chỗ 10 phút, hiện SĐT đủ.",
          "'🎫 Bán vé': mở Bán nhanh điền sẵn thông tin.",
          "'Bỏ qua' / 'Hủy': ghi lý do.",
        ],
        tips: 'Đoàn nhiều xe cùng màu, ghi Đoàn A · xe 2/4.',
      },
    ],
    faq: [
      {
        q: 'Khách đã đăng ký nhưng báo đã đăng ký rồi?',
        a: 'Mỗi số điện thoại chỉ đứng một chỗ. Tìm dòng cũ ở danh sách rồi gọi hoặc hủy.',
      },
      {
        q: 'Đoàn 25 khách thấy 4 ô?',
        a: 'Đúng. Mỗi xe chở 7 khách nên đoàn tách thành từng xe, cùng màu để dễ nhận.',
      },
      {
        q: 'Tivi xem ở đâu?',
        a: 'Mở địa chỉ web thêm /tivi trên tivi. Khách quét QR vào /luot để xem lượt trên điện thoại.',
      },
    ],
  },
  {
    id: 'ctv',
    title: '6. CTV & Hoa hồng · Khách CTV',
    route: '/ctv',
    iconName: 'handshake',
    summary: 'Giữ chỗ khách CTV và bảng hoa hồng.',
    rolesInvolved: ['Cộng tác viên', 'Kinh doanh', 'Kế toán', 'Giám đốc'],
    features: [
      {
        name: 'Giữ chỗ',
        description: "Làm ở màn 'Khách CTV'.",
        howTo: [
          "'🙋 Ghi khách vừa tư vấn'.",
          "Nhập SĐT, số khách, gói → 'LƯU'.",
          "Ghi nhầm: 'Hủy' (khi khách chưa mua).",
        ],
      },
      {
        name: 'Quầy xem khách CTV',
        description: "Quầy vé mở 'Khách CTV' thấy khách CTV hôm nay, kể cả khách chưa tới quầy.",
        howTo: [
          'Tra bằng 3 số cuối, số điện thoại, tên khách hoặc tên CTV.',
          "Khách chưa mua: bấm '⏳ Đưa vào hàng chờ' (giữ cả gói và CTV).",
          "Có xe đi ngay: bấm '🎫 Bán vé', màn Bán nhanh điền sẵn gói, số xe và CTV.",
          'Khách đã mua vé hiện mã đơn.',
        ],
        tips: 'Quầy thấy SĐT đủ ở bảng này, mỗi lần xem được ghi lại.',
      },
      {
        name: 'Bảng hoa hồng',
        description: 'Khách ghi, khách mua, tỉ lệ chuyển đổi, hoa hồng chốt và dự kiến.',
        howTo: ['Chọn kỳ hoặc khoảng ngày.', "'⬇ Xuất Excel' nếu có quyền."],
      },
    ],
    faq: [
      {
        q: 'Khách đã mua mà không có hoa hồng?',
        a: 'Hoa hồng chốt khi đơn Hoàn tất. Đơn còn đang chờ / đang chạy nằm ở cột Dự kiến.',
      },
      {
        q: 'Báo “Khách này đã được ghi hôm nay”?',
        a: 'Số đó đã được giữ chỗ trong ngày. Liên hệ quầy vé để xác nhận.',
      },
    ],
  },
  {
    id: 'tong-quan',
    title: '1. Tổng quan & Báo cáo',
    route: '/tong-quan',
    iconName: 'chart',
    summary: 'Doanh thu, số khách, hàng chờ, đội xe, cảnh báo và báo cáo theo kỳ.',
    rolesInvolved: ['Bán vé', 'Điều hành', 'Kế toán', 'Kinh doanh', 'Giám đốc'],
    features: [
      {
        name: 'Tổng quan ngày',
        description: 'Tính theo ngày giờ Việt Nam, không tính đơn hủy.',
        howTo: ['Chọn ngày.', 'Đọc mục Cảnh báo: chuyến quá giờ, đơn chờ trên 10 phút.'],
        shots: [SHOTS.tqNgay],
      },
      {
        name: 'Báo cáo theo kỳ',
        description: 'So với kỳ trước, theo nguồn, gói, quầy, xe, lái xe.',
        howTo: [
          "Chọn 'Hôm nay' / 'Tuần này' / 'Tháng này' / 'Năm nay' hoặc khoảng ngày.",
          "'⬇ Xuất Excel' nếu có quyền.",
        ],
        tips: 'Mỗi lần xem tối đa 1 năm.',
      },
      {
        name: 'Báo cáo quầy vé',
        description: "Tab 'Báo cáo quầy vé': tiền, số xe đi, số lượng từng gói và từng đơn.",
        howTo: [
          "Mở Tổng quan, bấm tab 'Báo cáo quầy vé'.",
          "Chọn 'Hôm nay' / 'Tuần này' / 'Tháng này' hoặc khoảng ngày (tối đa 3 tháng).",
          'Đọc tiền mặt, chuyển khoản, bù giờ, đơn hủy; bảng từng gói, quầy, nguồn khách.',
          "'⬇ Xuất file Excel (.xlsx)': trang Tổng hợp và trang Chi tiết đơn, có màu và kẻ bảng.",
        ],
        tips: 'Xuất Excel cần quyền riêng; mỗi lần xuất được ghi lại, SĐT trong file là dạng che.',
        shots: [SHOTS.tqBaoCaoQuay],
      },
    ],
    faq: [{ q: 'Không thấy phần Báo cáo?', a: 'Phần đó cần quyền xem báo cáo (kế toán, giám đốc).' }],
  },
  {
    id: 'nhan-su',
    title: '7. Nhân sự & Bảng giá',
    route: '/nhan-su',
    iconName: 'users',
    summary: "Ba tab: 'Nhân sự', 'Chấm công', 'Bảng giá'.",
    rolesInvolved: ['Giám đốc'],
    features: [
      {
        name: 'Nhân sự',
        description: 'Thêm, sửa, khoá, mã kích hoạt.',
        howTo: ["'+ Thêm nhân sự'.", "'Mã kích hoạt' → 'Xem mã'.", "'Cấp lại mật khẩu' / 'Khoá'."],
      },
      {
        name: 'Chấm công',
        description: 'Chấm công theo định vị, tổng hợp tháng.',
        howTo: [
          'Chọn ngày.',
          "'Cấu hình': giờ vào ca, cho phép trễ (0–120 phút), bán kính (30–1000 m).",
          "'Xuất CSV'.",
        ],
        tips: 'Hệ thống chỉ đếm số lần trễ, không tự xử phạt.',
      },
      {
        name: 'Bảng giá',
        description: 'Giá mỗi xe của từng gói.',
        howTo: [
          "'Sửa' gói hoặc '+ Thêm gói' (mã dạng T01…T99).",
          'Giá là bội số 1.000đ.',
          "Ghi 'Lý do sửa' → 'Lưu'.",
        ],
        tips: 'Giá mới chỉ áp dụng cho đơn bán sau đó; đơn cũ giữ số tiền đã chốt.',
      },
    ],
    faq: [{ q: 'Gói để trống số phút nghĩa là gì?', a: 'Gói theo tuyến, không tính bù giờ.' }],
  },
  {
    id: 'cai-dat',
    title: 'Cài đặt',
    route: '/cai-dat',
    iconName: 'settings',
    summary:
      'Phân quyền, tài khoản ngân hàng, cấu hình chung, nhật ký, chất lượng dịch vụ. Mỗi người chỉ thấy tab mình có quyền.',
    rolesInvolved: ['Giám đốc', 'Kế toán', 'Điều hành', 'Bán vé'],
    features: [
      {
        name: 'Phân quyền',
        description: 'Quyền theo vai trò và quyền riêng từng người.',
        howTo: ['Chọn vai trò, bật / tắt quyền, ghi lý do.', "Quyền riêng: 'Kế thừa' / 'Cho phép' / 'Cấm'."],
        tips: 'Chỉ cấp được quyền mình đang có.',
      },
      {
        name: 'Tài khoản ngân hàng',
        description: 'Dùng để in mã VietQR trên vé, phiếu thu.',
        howTo: [
          "'+ Thêm tài khoản' (tối đa 5).",
          'Chọn đúng một tài khoản mặc định.',
          "Xem thử mã QR rồi 'Lưu'.",
        ],
        tips: 'Chuyển thử một số tiền nhỏ để chắc đúng chủ tài khoản.',
      },
      {
        name: 'Cấu hình chung',
        description: 'Số khiếu nại in trên vé, điểm trả khách.',
        howTo: ['Điểm trả khách ngăn cách bằng dấu |.', "'Lưu'."],
      },
      {
        name: 'Nhật ký',
        description: 'Ai sửa gì, lúc nào.',
        howTo: ["Lọc theo bảng, mã, người, ngày → 'Tìm'."],
        tips: 'Tối đa 100 dòng mới nhất, SĐT được che.',
      },
      {
        name: 'Chất lượng dịch vụ',
        description: 'Khen, góp ý, sự cố, đồ thất lạc.',
        howTo: [
          "'+ Ghi phản hồi' (không ghi SĐT khách trong nội dung).",
          "'Xử lý' → chọn trạng thái, ghi cách xử lý.",
        ],
      },
    ],
    faq: [
      {
        q: 'Xác thực 2 lớp ở đâu?',
        a: 'Bấm vào tên mình ở góc trên để đăng ký điện thoại. Công ty đang tạm tắt yêu cầu này.',
      },
    ],
  },
]
