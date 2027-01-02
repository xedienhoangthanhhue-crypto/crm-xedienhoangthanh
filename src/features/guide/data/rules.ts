import type { RuleGroup } from '../types'

export const rules: RuleGroup[] = [
  {
    id: 'tien',
    title: 'Tính tiền',
    iconName: 'calculator',
    rules: [
      { rule: 'Số xe', detail: 'Số khách ÷ 7, làm tròn lên.', where: '/ban-nhanh' },
      { rule: 'Tiền vé', detail: 'Giá gói × số xe. Máy chủ tính, không gõ tay.', where: '/ban-nhanh' },
      {
        rule: 'Tiền bù giờ',
        detail:
          'Trễ 6–9 phút: 30.000đ · 10–14: 60.000đ · 15–19: 90.000đ · 20–24: 120.000đ · 25–29: 150.000đ · từ 30: 250.000đ. Nhân số xe.',
        where: '/dieu-xe',
      },
      {
        rule: 'Không thu bù giờ',
        detail:
          'Trễ từ 5 phút trở xuống (gói 30 phút: từ 6 phút trở xuống), và các gói đón trả tại bến xe Nguyễn Hoàng.',
        where: '/dieu-xe',
      },
      {
        rule: 'Miễn bù giờ',
        detail:
          'Chỉ điều hành / giám đốc, có lý do, trước khi quầy thu tiền. Quầy chỉ được xin, không tự miễn.',
        where: '/yeu-cau-nhan-vien',
      },
      { rule: 'Hoa hồng CTV', detail: 'Số xe × mức của CTV, chốt khi đơn Hoàn tất.', where: '/ctv' },
      { rule: 'Đổi giá gói', detail: 'Chỉ áp dụng đơn bán sau đó.', where: '/nhan-su' },
    ],
  },
  {
    id: 'trang-thai',
    title: 'Trạng thái đơn, hủy và đổi',
    iconName: 'flag',
    rules: [
      {
        rule: 'Bốn trạng thái đơn',
        detail: "'Chờ điều xe' → 'Đang chạy' → 'Hoàn tất', hoặc 'Hủy'. Hoàn tất / Hủy không mở lại.",
        where: '/ban-ve',
      },
      { rule: 'Hủy, đổi gói', detail: "Chỉ khi đơn 'Chờ điều xe', phải ghi lý do.", where: '/ban-ve' },
      { rule: 'Hủy là hoàn 100%', detail: "Hoàn xong bấm 'Đã hoàn' ở Đối soát.", where: '/doi-soat' },
      { rule: 'Đơn đã thu', detail: 'Không quay về chưa thu.', where: '/ban-ve' },
      { rule: 'Một xe một đơn', detail: 'Một xe không chạy hai đơn cùng lúc.', where: '/dieu-xe' },
      {
        rule: 'Không xoá cứng',
        detail: "Đơn, khách, nhân viên, xe chỉ đổi trạng thái (xe: 'Ngừng', nhân viên: khoá).",
        where: '/doi-xe',
      },
    ],
  },
  {
    id: 'ca',
    title: 'Chốt ca và đối soát',
    iconName: 'wallet',
    rules: [
      {
        rule: 'Chặn chốt ca',
        detail: 'Còn chờ duyệt miễn bù giờ, hoặc còn tiền khách dọc đường chưa nộp.',
        where: '/doi-soat',
      },
      { rule: 'Lệch tiền', detail: 'Phải ghi lý do mới chốt được.', where: '/doi-soat' },
      {
        rule: 'Sau khi chốt',
        detail: 'Không hủy / đổi vé của ngày và quầy đó. Mở lại ca: kế toán hoặc giám đốc, có lý do.',
        where: '/doi-soat',
      },
      {
        rule: 'Điều kiện đối soát',
        detail: 'Đã thu tiền, chưa hủy, không chờ duyệt miễn, bù giờ đã thu.',
        where: '/doi-soat',
      },
      { rule: 'Tiền đổi sau đối soát', detail: 'Dấu đối soát tự gỡ.', where: '/doi-soat' },
    ],
  },
  {
    id: 'gioi-han',
    title: 'Thời hạn và giới hạn nhập liệu',
    iconName: 'clock',
    rules: [
      {
        rule: 'Khách chờ từ 10 phút',
        detail: 'Tô đỏ ở màn Điều xe, màn lái xe và cảnh báo ở Tổng quan.',
        where: '/dieu-xe',
      },
      { rule: 'Lý do cho xe chạy không quét', detail: '3–150 ký tự.', where: '/dieu-xe' },
      {
        rule: 'Giữ chỗ CTV',
        detail: 'Trong ngày; SĐT 10 số; 1–99 khách; mỗi số một lần mỗi ngày.',
        where: '/khach-ctv',
      },
      { rule: 'Số khách trên một đơn', detail: '1–99. Khách dọc đường tối đa 7.', where: '/ban-nhanh' },
      {
        rule: 'Hóa đơn điện tử',
        detail: 'Đủ tên công ty, mã số thuế từ 10 số, địa chỉ.',
        where: '/ban-nhanh',
      },
      { rule: 'Báo hỏng xe', detail: 'Mô tả 3–500 ký tự.', where: '/lai-xe' },
      {
        rule: 'Mật khẩu và mã kích hoạt',
        detail: 'Mật khẩu từ 8 ký tự; mã 6 số; sai 5 lần trong 30 phút bị khoá 30 phút.',
      },
      { rule: 'Chấm công', detail: 'Phải bật định vị và ở trong bán kính cho phép.', where: '/nhan-su' },
    ],
  },
  {
    id: 'bao-mat',
    title: 'Quyền và bảo mật',
    iconName: 'shield',
    rules: [
      {
        rule: 'Quyền kiểm ở máy chủ',
        detail: 'Mở được đường dẫn không có nghĩa là làm được; thiếu quyền sẽ bị từ chối.',
      },
      {
        rule: 'SĐT khách bị che',
        detail:
          'Trên màn hình chỉ hiện dạng che. Vé in đủ số; quá 200 vé mỗi giờ một người thì in số che. Ngoại lệ: bảng Khách CTV của quầy hiện số đủ (có ghi lại); tivi và trang xem lượt chỉ hiện số che.',
        where: '/ban-ve',
      },
      {
        rule: 'Lái xe xem SĐT',
        detail: 'Chỉ đơn đang giữ và 2 ngày sau chuyến; mỗi lần xem đều ghi lại.',
        where: '/lai-xe',
      },
      { rule: 'Tra cứu liên tục', detail: 'Tra SĐT quá nhanh sẽ bị máy chặn tạm.', where: '/ban-nhanh' },
      {
        rule: 'Xác thực 2 lớp',
        detail:
          'Áp dụng cho đổi giá, đổi quyền, tài khoản ngân hàng, xuất file, mở lại ca khi công tắc bật. Hiện đang tạm tắt (12/2026).',
        where: '/xac-thuc',
      },
      {
        rule: 'Nhật ký',
        detail: 'Sửa đơn, tiền, quyền đều lưu người làm, giờ, trước và sau.',
        where: '/cai-dat',
      },
      {
        rule: 'Tài khoản dùng riêng',
        detail: 'Mỗi người một tài khoản. Dùng chung là không truy được ai làm.',
      },
    ],
  },
]
