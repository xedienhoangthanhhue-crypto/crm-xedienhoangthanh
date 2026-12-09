import type { ModuleGuide } from '../types'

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
          "Chọn '📍 Quầy'.",
          'Nhập số khách, chọn gói (phím 1–8).',
          "Chọn '💵 Tiền mặt' hoặc '🏦 Chuyển khoản'.",
          "Bấm 'BÁN' hoặc Enter.",
        ],
        tips: 'Bán xong chưa có xe nào được gán: sang Điều xe chọn lái xe.',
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
        a: 'Công ty bỏ xếp lượt tự động. Vào Điều xe chọn lái xe cho đơn đó.',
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
        howTo: ['Gõ 3 số cuối, cả số, tên khách hoặc mã đơn.', "Bấm 'Bỏ tra' / 'Xóa lọc' để quay lại."],
        tips: 'Tra cứu trong 30 ngày gần nhất.',
      },
      {
        name: 'In vé / tạo đơn',
        description: 'In lại vé hoặc bán thêm ngay trong màn.',
        howTo: ["Bấm '🖨️ In vé' ở dòng đơn.", "Bán mới: '➕ Tạo khách hàng & xuất vé'."],
      },
      {
        name: 'Đổi gói, hủy đơn',
        description: "Chỉ khi đơn còn 'Chờ điều xe'.",
        howTo: [
          "'✎ Đổi gói / số khách' → 'Lý do đổi' → 'Lưu thay đổi'.",
          "'✕ Hủy đơn' → 'Lý do hủy' → 'Hủy đơn này'.",
        ],
        tips: 'Hủy đơn đã thu thì hoàn 100% và ghi nhận ở Đối soát.',
      },
      {
        name: 'Ảnh vé và ảnh trả khách',
        description: 'Bằng chứng khi khách khiếu nại.',
        howTo: ["Bấm '📷 Ảnh vé & ảnh trả khách' ở đơn.", "Xem cả ngày ở '📷 Kho ảnh trả khách'."],
        tips: 'Link xem ảnh chỉ có hiệu lực vài phút.',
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
        name: 'Giao lái xe',
        description: 'Chọn người chạy cho từng đoàn.',
        howTo: ['Chọn lái xe trong danh sách đã báo sẵn sàng.', "Bấm 'Giao N lái xe ra đón khách'."],
      },
      {
        name: 'Hoàn tất chuyến',
        description: 'Khi xe đã trả khách mà đơn chưa tự đóng.',
        howTo: [
          "Bấm '✓ Hoàn tất chuyến & Trả xe'.",
          'Kiểm số phút quá và tiền bù giờ máy tính.',
          'Xác nhận.',
        ],
        tips: "Có '📷 Đã có ảnh' thì giờ tính đến lúc lái xe gửi ảnh, bấm trễ không làm tiền thay đổi.",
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
      },
    ],
    faq: [
      { q: 'Lái xe đã giao nhưng không ra?', a: "Bấm 'Gỡ lái xe để chọn người khác' và ghi lý do." },
      {
        q: 'Hết xe sẵn sàng?',
        a: "Màn hiện giờ dự kiến có xe về ('🚗 Dự kiến có xe về lúc …'). Đơn nằm chờ trong hàng.",
      },
    ],
  },
  {
    id: 'lai-xe',
    title: 'Lái xe & Hàng lượt',
    route: '/lai-xe',
    iconName: 'steering',
    summary: 'Màn điện thoại của lái xe; tổ trưởng và điều hành thấy thêm bảng hàng lượt và nhật ký.',
    rolesInvolved: ['Lái xe', 'Tổ trưởng', 'Điều hành', 'Bán vé', 'Giám đốc'],
    features: [
      {
        name: 'Ca lái',
        description: 'Nhận xe, báo sẵn sàng, nghỉ, tan ca.',
        howTo: ["'🚗 NHẬN XE'.", "'📍 BÁO SẴN SÀNG'.", "'☕ TẠM NGHỈ' / '🏁 TAN CA'."],
      },
      {
        name: 'Chuyến đang giao',
        description: 'Quét vé, trả khách, thu bù giờ.',
        howTo: [
          "'🔳 QUÉT VÉ & BẮT ĐẦU'.",
          "'📷 ĐÃ TRẢ KHÁCH' kèm ảnh.",
          "Thu theo ô '⏱️ THU TIỀN BÙ GIỜ CỦA KHÁCH'.",
        ],
      },
      {
        name: 'Điều hàng lượt',
        description: 'Dành cho người có quyền.',
        howTo: [
          'Mũi tên lên / xuống đổi thứ tự một bậc.',
          "'Chuyển lượt' khi người tới lượt không ra.",
          "'Xác nhận' mục đổi xe, làm thay ca.",
        ],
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
    summary: 'Tổng thu trong ngày, đối soát, bù giờ chưa nộp, hoàn tiền, chốt ca, phiếu chi.',
    rolesInvolved: ['Bán vé', 'Kế toán', 'Giám đốc'],
    features: [
      {
        name: 'Đối soát',
        description: 'Xác nhận tiền khớp đơn.',
        howTo: ['Chọn ngày, lọc.', "'Xác nhận khớp' hoặc 'Đối soát tất cả khoản chờ'."],
        tips: 'Chỉ Kế toán và Giám đốc đối soát được.',
      },
      {
        name: 'Chốt ca',
        description: 'Hiện số theo máy, báo Khớp / Thiếu / Thừa.',
        howTo: ["'Đếm tiền & chốt ca' ở đúng quầy.", 'Nhập tiền mặt và chuyển khoản.', "'Chốt ca'."],
      },
      {
        name: 'Bù giờ và hoàn tiền',
        description: 'Các khoản còn treo.',
        howTo: ["'Tiền bù giờ lái xe chưa nộp' → 'Đã nhận'.", "'Hoàn tiền cho khách' → 'Đã hoàn'."],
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
        a: 'Xem cột Trạng thái: chưa thu tiền, đã hủy, chờ duyệt miễn bù giờ hoặc lái xe chưa nộp bù giờ.',
      },
      {
        q: 'Đã chốt ca rồi lại bán thêm vé?',
        a: 'Màn cảnh báo số theo máy đã đổi sau khi chốt. Báo kế toán xem lại.',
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
        description: 'Số khiếu nại in trên vé, điểm trả khách, ngưỡng miễn bù giờ.',
        howTo: ['Điểm trả khách ngăn cách bằng dấu |.', 'Ngưỡng miễn bù giờ từ 0 đến 60 phút.', "'Lưu'."],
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
