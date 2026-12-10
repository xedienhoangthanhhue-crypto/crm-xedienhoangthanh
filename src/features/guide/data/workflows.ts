import type { WorkflowDiagram, WorkflowNode } from '../types'

/** Đánh số bước theo thứ tự khai báo. Nội dung đối chiếu code ngày 09/12/2026 (AGENTS 10: không ghi SĐT, số tài khoản). */
function steps(prefix: string, list: Omit<WorkflowNode, 'id' | 'stepNumber'>[]): WorkflowNode[] {
  return list.map((n, i) => ({ ...n, id: `${prefix}-${i + 1}`, stepNumber: i + 1 }))
}

export const workflows: WorkflowDiagram[] = [
  {
    id: 'ban-ve',
    code: 'SOP-QV-01',
    title: 'Bán vé tại quầy',
    description: 'Từ lúc khách đến quầy tới lúc cầm vé trên tay. Vé chỉ in sau khi máy chủ lưu thành công.',
    primaryRole: 'Bán vé (quầy)',
    nodes: steps('qv1', [
      {
        title: 'Chọn quầy, số khách, gói',
        role: 'Bán vé',
        action: 'Chọn đúng quầy đang đứng, nhập số khách rồi chọn gói.',
        screen: '/ban-nhanh',
        details: [
          "Kiểm tra ô '📍 Quầy' đúng quầy mình: tiền vé tính vào ca của quầy này.",
          "'① SỐ KHÁCH': trẻ dưới 6 tuổi ngồi chân người lớn không tính.",
          "'② CHỌN GÓI (phím 1–8)'. Số xe = số khách chia 7, làm tròn lên. Tiền = giá gói × số xe.",
          "Khách do CTV giới thiệu đã ghi sẵn: ô '🙋 Khách CTV', gõ 3 số cuối SĐT rồi bấm 'Dùng'.",
        ],
      },
      {
        title: 'Thông tin thêm',
        role: 'Bán vé',
        action: 'Lấy SĐT khách (không bắt buộc), nguồn CTV và thông tin hóa đơn nếu có.',
        screen: '/ban-nhanh',
        details: [
          "Ô '📞 SỐ ĐIỆN THOẠI KHÁCH (không bắt buộc)'.",
          "Nếu hiện '⚠ Số này đã có đơn hôm nay', hỏi lại khách để tránh bán trùng đoàn.",
          "'+ Thêm: tên trưởng đoàn, nguồn CTV, hóa đơn'. Nguồn là CTV thì phải chọn CTV.",
          "Khách lấy hóa đơn: tick '🧾 Khách lấy hóa đơn điện tử', nhập tên công ty, mã số thuế (từ 10 số), địa chỉ.",
        ],
      },
      {
        title: 'Thu tiền',
        role: 'Bán vé',
        action: 'Chọn tiền mặt hoặc chuyển khoản và chỉ xuất vé khi đã cầm tiền.',
        screen: '/ban-nhanh',
        details: [
          "'💵 Tiền mặt': thu đủ rồi bấm 'BÁN' (hoặc Enter).",
          "'🏦 Chuyển khoản': bấm 'BÁN', đưa khách quét mã, thấy tiền về mới bấm '✅ ĐÃ NHẬN TIỀN · XUẤT VÉ'.",
          "Khách chưa chuyển được: bấm 'Hủy · khách chưa chuyển'.",
        ],
        caution:
          'Không xuất vé khi chỉ nghe khách nói đã chuyển. Phải thấy tiền về hoặc màn hình báo chuyển THÀNH CÔNG.',
      },
      {
        title: 'In vé và dặn khách',
        role: 'Bán vé',
        action: 'In vé, đưa khách và dặn giữ vé để lái xe quét khi lên xe.',
        screen: '/ban-nhanh',
        details: [
          'Vé in đủ SĐT khách (nếu có nhập) và mã QR ở cuối vé.',
          "Cửa sổ in bị chặn: cho phép pop-up, rồi vào '2. Bán vé' bấm '🖨️ In vé'.",
          "Báo 'CHƯA LƯU ĐƯỢC VÉ': kiểm tra mạng, bấm BÁN lại. Không tự viết vé tay.",
        ],
        caution: 'Mất vé là mất cách bắt đầu chuyến bằng quét mã, quầy phải xác nhận tay kèm lý do.',
      },
    ]),
  },
  {
    id: 'giao-xe',
    code: 'SOP-DX-01',
    title: 'Khách chờ xe và lái xe nhận chuyến',
    description:
      'Lái xe tự thống nhất thứ tự đón với nhau, quét mã QR trên vé thì nhận chuyến đó. Mỗi xe một vé.',
    primaryRole: 'Bán vé · Lái xe · Điều hành',
    nodes: steps('dx1', [
      {
        title: 'Bán vé: mỗi xe một vé',
        role: 'Bán vé',
        action: 'Đoàn trên 7 khách được bán thành nhiều vé, vé nào xe đó.',
        screen: '/ban-nhanh',
        details: [
          '10 khách ra 2 vé (7 + 3), 15 khách ra 3 vé (7 + 7 + 1). Mỗi vé tính tiền 1 xe và có mã QR riêng.',
          'Máy in tất cả vé của đoàn một lượt; đưa mỗi lái xe đúng vé của xe mình.',
          'Muốn đổi số khách vượt 7 người trên một vé thì hủy vé và bán lại.',
        ],
      },
      {
        title: 'Xem khách đang chờ',
        role: 'Bán vé / Điều hành',
        action: 'Theo dõi, không xếp lái xe nữa.',
        screen: '/dieu-xe',
        details: [
          'Khách xếp theo giờ mua vé, chờ lâu nhất ở trên. Vé của đoàn có nhãn Xe 1/2, Xe 2/2.',
          'Chờ từ 10 phút trở lên tô đỏ để quầy nhắc lái xe.',
        ],
      },
      {
        title: 'Lái xe tự thống nhất thứ tự',
        role: 'Lái xe',
        action:
          'Trong nhóm Zalo của lái xe, thống nhất ai đón đoàn nào. Xe về trước thì đón đoàn chờ lâu nhất.',
        screen: '/lai-xe',
        details: [
          "Màn '/lai-xe' có danh sách khách đang chờ kèm tên khách và số điện thoại đã che (090****4567).",
          'Lái xe không xem được số đủ của khách đang chờ. Cần liên hệ khách thì báo quầy.',
        ],
      },
      {
        title: 'Quét QR để nhận chuyến',
        role: 'Lái xe',
        action: "Bấm '📷 QUÉT QR TRÊN VÉ — NHẬN CHUYẾN' rồi quét mã trên vé của khách mình đón.",
        screen: '/lai-xe',
        details: [
          'Quét xong, máy ghi tên lái xe, số xe và bắt đầu tính giờ của riêng xe đó.',
          'Quầy thấy ngay tên lái xe và số xe trên vé trong Điều xe.',
          'Phải Vào ca và nhận xe (kiểm xe) trước. Đang chở khách thì chưa nhận thêm vé.',
        ],
      },
      {
        title: 'Không quét được vé',
        role: 'Bán vé / Điều hành',
        action: "Bấm 'Lái xe không quét được vé? Cho xe chạy', chọn lái xe, ghi lý do 3–150 ký tự.",
        screen: '/dieu-xe',
        details: ['Chọn trong các lái xe đã vào ca và nhận xe.'],
        caution:
          "Chuyến chạy không quét vé được ghi lại và hiện '⚠ Chạy không quét vé' kèm lý do trên '📋 Bảng tin chuyến hôm nay'.",
      },
    ]),
  },
  {
    id: 'vao-ca',
    code: 'SOP-LX-01',
    title: 'Lái xe vào ca và nhận xe',
    description: 'Vào ca, nhận xe, kiểm xe. Phải xong mới quét QR nhận chuyến được.',
    primaryRole: 'Lái xe',
    nodes: steps('lx1', [
      {
        title: 'Điểm danh công',
        role: 'Lái xe',
        action: "Bấm '📍 Điểm danh' ở góc trên rồi bấm 'Vào ca'.",
        screen: '/lai-xe',
        details: [
          'Cho phép trình duyệt dùng vị trí.',
          'Đứng quá xa bãi / quầy máy sẽ từ chối.',
          "Cuối ca bấm lại, chọn 'Ra ca'.",
        ],
      },
      {
        title: 'Nhận xe và kiểm xe',
        role: 'Lái xe',
        action: "Chọn xe, nhập % pin, tick đủ 5 mục kiểm rồi bấm '🚗 NHẬN XE'.",
        screen: '/lai-xe',
        details: ['5 mục: lốp xe; đèn - xi nhan - còi; phanh; gương; ghế và sàn.', 'Pin nhập từ 0 đến 100.'],
        caution: 'Tick là xác nhận đã kiểm thật. Hỏng gì thì báo hỏng, không tick cho qua.',
      },
      {
        title: 'Chờ nhận chuyến',
        role: 'Lái xe',
        action: 'Xem khách đang chờ, thống nhất với anh em rồi quét QR trên vé để nhận chuyến.',
        screen: '/lai-xe',
        details: [
          'Không cần bấm báo sẵn sàng. Vào ca và nhận xe là sẵn sàng.',
          'Thứ tự đón do lái xe tự thống nhất, hệ thống không xếp.',
        ],
      },
      {
        title: 'Nghỉ giữa ca / tan ca',
        role: 'Lái xe',
        action: 'Bấm đúng nút để quầy không gọi nhầm.',
        screen: '/lai-xe',
        details: [
          "'☕ TẠM NGHỈ' khi nghỉ giữa ca, quay lại bấm '↩️ QUAY LẠI LÀM'.",
          "'🏁 TAN CA': xe chuyển 'Đang sạc'. Vào lại bấm '↩️ QUAY LẠI CA'.",
          'Đang chở khách thì phải xong chuyến mới nghỉ được.',
        ],
      },
    ]),
  },
  {
    id: 'cuoc-xe',
    code: 'SOP-LX-02',
    title: 'Một chuyến xe: đón, chạy, trả khách',
    description: 'Quét mã QR trên vé để bắt đầu, chụp ảnh khách xuống xe để kết thúc.',
    primaryRole: 'Lái xe',
    nodes: steps('lx2', [
      {
        title: 'Nhận báo TỚI LƯỢT',
        role: 'Lái xe',
        action: 'Đọc mã đơn, số khách, số xe rồi ra đón ngay.',
        screen: '/lai-xe',
        details: [
          "Cần gọi khách: bấm '📞 Xem SĐT khách', bấm vào số để gọi, số tự ẩn sau 1 phút.",
          "Không đón được: bấm 'Không đón được (vắng / bận) — trả đơn về quầy'.",
        ],
        caution: 'Mỗi lần xem SĐT đều được ghi lại. Không lưu số khách vào danh bạ riêng.',
      },
      {
        title: 'Khách lên xe: quét vé',
        role: 'Lái xe',
        action: "Bấm '🔳 QUÉT VÉ & BẮT ĐẦU' và đưa mã QR cuối vé vào khung.",
        screen: '/lai-xe',
        details: [
          'Camera quét trực tiếp, không cần chụp. Chỉ khi không mở được camera mới có nút chụp ảnh mã.',
          'Mở app trong Zalo thì không quét được: mở bằng Chrome hoặc Safari.',
          "Không quét được: nhờ quầy bấm 'Cho xe chạy', rồi bấm dòng 'Không quét được?…' trên màn.",
        ],
        caution:
          'Vé của đơn khác, vé đã hủy hoặc mã lạ đều bị máy từ chối. Không chở khách không có đơn trên app.',
      },
      {
        title: 'Trả khách',
        role: 'Lái xe',
        action: "Chọn điểm trả rồi bấm '📷 ĐÃ TRẢ KHÁCH' và chụp khách vừa xuống xe.",
        screen: '/lai-xe',
        details: [
          "Chọn ở '📍 Trả khách ở đâu?' hoặc 'Khác…' rồi gõ nơi khách xuống.",
          "Xem lại ảnh cho rõ rồi bấm '✅ GỬI ẢNH · XONG CHUYẾN'.",
          'Xe cuối cùng của đoàn trả khách thì đơn tự chuyển Hoàn tất.',
        ],
        caution:
          'Giờ trả tính theo giờ máy chủ nhận ảnh. Gửi trễ là khách bị tính thêm giờ, gửi sớm khi khách chưa xuống là gian lận.',
      },
      {
        title: 'Thu bù giờ (nếu có)',
        role: 'Lái xe',
        action: "Báo khách số tiền hiện ở ô '⏱️ THU TIỀN BÙ GIỜ CỦA KHÁCH' và thu đúng số đó.",
        screen: '/lai-xe',
        details: [
          "Khách trả tiền mặt: bấm '💵 Đã thu tiền mặt', nộp cho quầy / kế toán.",
          "Khách chuyển khoản: bấm '🏦 Khách chuyển khoản', cho khách quét mã công ty, thấy báo thành công bấm '✓ Khách đã chuyển'.",
        ],
        caution: 'Chỉ thu đúng số máy hiện. Không nhận chuyển khoản vào tài khoản cá nhân.',
      },
    ]),
  },
  {
    id: 'bu-gio',
    code: 'SOP-BG-01',
    title: 'Bù giờ: tính, miễn giảm, nộp tiền',
    description: 'Khách đi quá giờ gói. Máy chủ tính tiền, mọi khoản miễn giảm đều có lý do và người duyệt.',
    primaryRole: 'Bán vé · Điều hành · Lái xe',
    nodes: steps('bg1', [
      {
        title: 'Máy chủ tính',
        role: 'Hệ thống',
        action: 'Tính phút quá và tiền ngay khi chuyến Hoàn tất.',
        screen: '/dieu-xe',
        details: [
          'Tiền = giá gói ÷ số phút gói × số phút quá × số xe, làm tròn lên nghìn.',
          "Quá không quá ngưỡng (mặc định 5 phút, chỉnh ở 'Cài đặt → Cấu hình chung') thì không thu.",
          'Gói không ghi số phút (theo tuyến) thì không có bù giờ.',
        ],
      },
      {
        title: 'Miễn / giảm khi quầy bấm Hoàn tất',
        role: 'Bán vé',
        action: "Muốn giảm phải ghi 'Lý do giảm / miễn'.",
        screen: '/dieu-xe',
        details: [
          "Bấm '✓ Hoàn tất chuyến & Trả xe', chọn 'Thu đủ' hoặc 'Không thu (0đ)' hoặc gõ số.",
          'Quầy tự miễn tối đa 50.000đ mỗi chuyến.',
          "Miễn nhiều hơn: bấm '✓ Hoàn tất & gửi xin duyệt miễn'. Trong lúc chờ vẫn thu đủ.",
        ],
        caution:
          'Chuyến lái xe đã gửi ảnh trả khách thì tự Hoàn tất với đủ tiền bù giờ, không còn hộp miễn giảm này.',
      },
      {
        title: 'Duyệt miễn',
        role: 'Điều hành / Giám đốc',
        action: "Xem mục '⚖️ Chờ duyệt miễn bù giờ' rồi duyệt hoặc từ chối.",
        screen: '/dieu-xe',
        details: [
          "'✓ Duyệt miễn' hoặc '✕ Từ chối' → ghi lý do → 'Từ chối, thu đủ'.",
          'Người đề nghị không tự duyệt cho mình.',
        ],
        caution: 'Còn chuyến chờ duyệt thì quầy không chốt ca được và đơn chưa đối soát được.',
      },
      {
        title: 'Nhận tiền lái xe nộp',
        role: 'Bán vé / Kế toán',
        action: 'Nhận đủ tiền rồi mới xác nhận.',
        screen: '/doi-soat',
        details: [
          "Mục 'Tiền bù giờ lái xe chưa nộp': lái xe đã bấm thu thì bấm 'Đã nhận'.",
          "Lái xe chưa bấm thu: bấm 'Đã nhận tiền mặt' hoặc 'Đã nhận CK'.",
          'Chưa nhận thì đơn không đối soát được.',
        ],
        caution: 'Người lái chính chuyến đó không được tự xác nhận mình đã nộp.',
      },
    ]),
  },
  {
    id: 'doc-duong',
    code: 'SOP-LX-03',
    title: 'Khách dọc đường',
    description: 'Lái xe tự tạo vé cho khách gặp ngoài đường, thu tiền mặt và nộp lại.',
    primaryRole: 'Lái xe',
    nodes: steps('lx3', [
      {
        title: 'Tạo vé',
        role: 'Lái xe',
        action: "Mở '🙋 Có khách dọc đường muốn đi', chọn số khách và gói.",
        screen: '/lai-xe',
        details: [
          'Tối đa 7 khách (1 xe). Phải đã nhận xe và đang không có khách.',
          "Ghi 'Đón ở đâu?', bấm '✅ Tạo vé & chở khách' rồi 'Tạo vé và chạy'.",
        ],
        caution: 'Chở khách mà không tạo vé là thất thoát doanh thu.',
      },
      {
        title: 'Thu tiền và trả khách',
        role: 'Lái xe',
        action: 'Thu đúng tiền gói, trả khách như chuyến thường.',
        screen: '/lai-xe',
        details: ["Trả khách bấm '📷 ĐÃ TRẢ KHÁCH' và chụp ảnh."],
      },
      {
        title: 'Nộp tiền tại quầy',
        role: 'Bán vé',
        action: "Nhận tiền mặt rồi bấm '✓ Đã nhận tiền'.",
        screen: '/dieu-xe',
        details: ["Khung '💵 Khách dọc đường — lái xe thu, quầy chưa nhận' liệt kê từng đơn."],
        caution: 'Còn đơn dọc đường chưa nộp thì không chốt ca được.',
      },
    ]),
  },
  {
    id: 'huy-doi',
    code: 'SOP-QV-02',
    title: 'Hủy đơn, đổi gói, hoàn tiền',
    description: 'Chỉ làm được khi xe chưa chạy. Hủy thì hoàn 100%.',
    primaryRole: 'Bán vé (quầy)',
    nodes: steps('qv2', [
      {
        title: 'Tìm đơn',
        role: 'Bán vé',
        action: 'Tra bằng 3 số cuối SĐT, cả số, tên khách hoặc mã đơn.',
        screen: '/ban-ve',
        details: ['Kết quả tra trong 30 ngày gần nhất.', "Chỉ đơn 'Chờ điều xe' mới đổi hoặc hủy được."],
      },
      {
        title: 'Đổi gói / số khách',
        role: 'Bán vé / Điều hành',
        action: "Bấm '✎ Đổi gói / số khách', ghi 'Lý do đổi' rồi 'Lưu thay đổi'.",
        screen: '/ban-ve',
        details: [
          'Tiền tăng: chọn cách khách trả thêm.',
          'Tiền giảm: cần quyền hủy đơn (quầy vé, giám đốc).',
          'Số xe đổi: lái xe đang ra đón quay lại đúng vị trí cũ trong hàng.',
        ],
      },
      {
        title: 'Hủy đơn',
        role: 'Bán vé / Giám đốc',
        action: "Bấm '✕ Hủy đơn', ghi 'Lý do hủy' rồi 'Hủy đơn này'.",
        screen: '/ban-ve',
        details: [
          'Thu lại vé giấy. Quét mã vé đã hủy sẽ hiện “VÉ ĐÃ HỦY”.',
          'Xe đã giao được trả về cho khách kế tiếp.',
        ],
        caution: 'Đơn đã chạy, đã Hoàn tất hoặc thuộc ca đã chốt thì không hủy được.',
      },
      {
        title: 'Hoàn tiền',
        role: 'Bán vé / Kế toán',
        action: "Trả tiền cho khách rồi bấm 'Đã hoàn'.",
        screen: '/doi-soat',
        details: ["Mục 'Hoàn tiền cho khách', chọn 'Tiền mặt' hoặc 'Chuyển khoản QR'."],
        caution: "Chỉ bấm 'Đã hoàn' khi tiền đã về tay khách.",
      },
    ]),
  },
  {
    id: 'chot-ca',
    code: 'SOP-KT-01',
    title: 'Chốt ca cuối ngày',
    description: 'Mỗi quầy (Sau Điện Thái Hòa, Cửa Hiển Nhơn) chốt một lần mỗi ngày.',
    primaryRole: 'Bán vé (quầy) · Kế toán',
    nodes: steps('kt1', [
      {
        title: 'Dọn việc tồn',
        role: 'Bán vé',
        action: 'Chờ xe về, hoàn tiền vé hủy, thu tiền lái xe còn giữ.',
        screen: '/doi-soat',
        details: [
          'Bị chặn khi: còn chuyến chờ duyệt miễn bù giờ, hoặc còn khách dọc đường chưa nộp tiền.',
          'Còn đơn đang chạy nên chờ, vì có thể phát sinh bù giờ.',
        ],
      },
      {
        title: 'Đếm tiền',
        role: 'Bán vé',
        action: 'Đếm tiền mặt bán vé và cộng tiền chuyển khoản theo sao kê.',
        screen: '/doi-soat',
        details: [
          'Không tính tiền lẻ để sẵn đầu ngày.',
          'Tiền bù giờ lái xe thu không nằm trong số của quầy.',
        ],
      },
      {
        title: 'Chốt',
        role: 'Bán vé',
        action: "Bấm 'Đếm tiền & chốt ca', nhập hai số, bấm 'Chốt ca'.",
        screen: '/doi-soat',
        details: [
          'Không có khoản nào thì gõ 0.',
          "Lệch: đếm lại; vẫn lệch thì ghi 'Lý do lệch (bắt buộc)' và bấm 'Chốt ca (có lệch)'.",
          'Chi tiền từ ngăn kéo không được tự trừ: ghi vào lý do lệch.',
        ],
        caution: 'Chốt xong không hủy / đổi được vé của ca đó.',
      },
      {
        title: 'Mở lại ca (khi sai)',
        role: 'Kế toán / Giám đốc',
        action: "Bấm 'Mở lại ca' và ghi lý do.",
        screen: '/doi-soat',
        details: ['Lý do từ 3 ký tự, được lưu vào nhật ký.'],
        caution: 'Thao tác nhạy cảm: cần xác thực 2 lớp khi công ty bật công tắc này.',
      },
    ]),
  },
  {
    id: 'doi-soat',
    code: 'SOP-KT-02',
    title: 'Đối soát tiền và phiếu chi',
    description: 'Kế toán xác nhận tiền đã thu khớp với đơn và ghi chi phí vận hành.',
    primaryRole: 'Kế toán',
    nodes: steps('kt2', [
      {
        title: 'Xem giao dịch trong ngày',
        role: 'Kế toán',
        action: 'Chọn ngày, lọc theo cách trả và trạng thái.',
        screen: '/doi-soat',
        details: ['Đơn đã thu là đối soát được ngay, không chờ chuyến Hoàn tất.'],
      },
      {
        title: 'Xác nhận khớp',
        role: 'Kế toán / Giám đốc',
        action: "Bấm 'Xác nhận khớp' từng đơn hoặc 'Đối soát tất cả khoản chờ'.",
        screen: '/doi-soat',
        details: [
          "Chưa đối soát được khi: 'Chưa thu tiền', 'Đã hủy', 'Chờ duyệt miễn bù giờ', 'Lái xe chưa nộp bù giờ'.",
          'Số tiền đơn thay đổi sau đó thì dấu đối soát tự gỡ, phải đối soát lại.',
        ],
        caution: 'Đối chiếu sao kê / tiền thật trước, không bấm hàng loạt cho xong.',
      },
      {
        title: 'Lập phiếu chi',
        role: 'Kế toán / Giám đốc',
        action: "Bấm '🧾 Lập phiếu chi vận hành', thêm món rồi 'Lưu phiếu chi'.",
        screen: '/doi-soat',
        details: [
          'Loại chi: Sửa chữa xe, Sạc điện, Văn phòng phẩm, Ăn uống, Khác.',
          'Bắt buộc người nhận tiền và ít nhất một món. Tổng do máy chủ tính.',
          'Xoá phiếu phải ghi lý do; phiếu chỉ bị ẩn, vẫn lưu lịch sử.',
        ],
      },
    ]),
  },
  {
    id: 'ctv',
    code: 'SOP-CTV-01',
    title: 'Khách của cộng tác viên và hoa hồng',
    description: 'CTV giữ chỗ bằng SĐT khách, quầy nhận ra bằng 3 số cuối, máy chủ tính hoa hồng.',
    primaryRole: 'Cộng tác viên · Kinh doanh',
    nodes: steps('ctv1', [
      {
        title: 'Ghi khách vừa tư vấn',
        role: 'CTV / Kinh doanh',
        action: "Nhập SĐT, số khách, gói muốn đi rồi bấm 'LƯU'.",
        screen: '/khach-ctv',
        details: [
          'SĐT đúng 10 số, bắt đầu bằng 0.',
          'Một SĐT chỉ được ghi một lần trong ngày.',
          'Giữ chỗ chỉ có hiệu lực trong ngày.',
        ],
        caution: 'Chỉ ghi khách mình tư vấn thật. Ghi khống để giữ hoa hồng là vi phạm.',
      },
      {
        title: 'Quầy bán cho khách CTV',
        role: 'Bán vé',
        action: "Gõ 3 số cuối ở ô '🙋 Khách CTV' rồi bấm 'Dùng'.",
        screen: '/ban-nhanh',
        details: ['Đơn tự gắn đúng CTV, không cần chọn tay.'],
      },
      {
        title: 'Chốt hoa hồng',
        role: 'Hệ thống',
        action: 'Đơn Hoàn tất thì hoa hồng = số xe × mức của CTV đó.',
        screen: '/ctv',
        details: ['Đơn hủy không có hoa hồng.', "Đơn chưa Hoàn tất nằm ở cột 'Dự kiến'."],
      },
      {
        title: 'Xem và xuất bảng hoa hồng',
        role: 'Kế toán / Kinh doanh / CTV',
        action: "Chọn 'Hôm nay', 'Tuần này', 'Tháng này' hoặc khoảng ngày.",
        screen: '/ctv',
        details: ['CTV chỉ thấy hoa hồng của mình.', "'⬇ Xuất Excel' cần quyền xuất báo cáo."],
      },
    ]),
  },
  {
    id: 'xe-hong',
    code: 'SOP-KTH-01',
    title: 'Xe hỏng và đưa xe trở lại',
    description: 'Xe lỗi phải ra khỏi hàng ngay để quầy không giao khách.',
    primaryRole: 'Lái xe · Kỹ thuật',
    nodes: steps('kth1', [
      {
        title: 'Báo hỏng',
        role: 'Lái xe',
        action: "Mở '🛠️ Báo hỏng xe · làm thay ca', mô tả lỗi rồi bấm 'BÁO HỎNG'.",
        screen: '/lai-xe',
        details: [
          'Mô tả 3–500 ký tự, ví dụ “lốp sau xẹp”.',
          "Xe chuyển 'Bảo trì', lái xe rời hàng.",
          'Đang có khách thì xong chuyến mới báo được.',
        ],
      },
      {
        title: 'Nhận xe khác',
        role: 'Lái xe',
        action: "Bấm '🔁 Đổi xe', chọn xe, ghi pin, tick kiểm xe và chọn lý do.",
        screen: '/lai-xe',
        details: [
          'Lý do: Xe hỏng, Hết pin, Đổi theo điều hành, Khác.',
          "Tổ trưởng / điều hành bấm 'Xác nhận' trong nhật ký lái xe.",
        ],
      },
      {
        title: 'Sửa xong, trả xe về đội',
        role: 'Kỹ thuật / Điều hành',
        action: "Ở thẻ xe bấm 'Sẵn sàng'.",
        screen: '/doi-xe',
        details: [
          "Điều hành có thể bấm 'Xe sửa xong' ngay trong nhật ký lái xe.",
          "Xe bỏ hẳn: 'Ngừng xe' kèm lý do, không xoá.",
        ],
        caution: 'Không đưa xe chưa sửa xong về Sẵn sàng.',
      },
    ]),
  },
  {
    id: 'nhan-vien-moi',
    code: 'SOP-NS-01',
    title: 'Thêm nhân viên và cấp tài khoản',
    description: 'Quản lý tạo hồ sơ, nhân viên tự đặt mật khẩu bằng mã 6 số.',
    primaryRole: 'Ban Giám đốc',
    nodes: steps('ns1', [
      {
        title: 'Tạo hồ sơ',
        role: 'Giám đốc',
        action: "Tab 'Nhân sự' → '+ Thêm nhân sự' → chọn đúng vai trò → 'Lưu'.",
        screen: '/nhan-su',
        details: ['SĐT 10–11 số dùng để đăng nhập.', 'Hoa hồng mỗi xe (cho CTV) tối đa 100.000đ.'],
        caution: 'Quyền lấy theo vai trò. Chọn sai vai trò là cấp thừa quyền.',
      },
      {
        title: 'Lấy mã kích hoạt',
        role: 'Giám đốc',
        action: "Bấm 'Mã kích hoạt' → 'Xem mã' và đọc ngay cho nhân viên.",
        screen: '/nhan-su',
        details: ["Mã chỉ xem được một lần. Đã xem rồi thì bấm 'Cấp lại mã'."],
        caution: 'Mỗi lần xem mã đều ghi nhật ký. Không gửi mã vào nhóm chat.',
      },
      {
        title: 'Kích hoạt',
        role: 'Nhân viên mới',
        action: "Tab 'Kích hoạt tài khoản': nhập SĐT, mã 6 số, đặt mật khẩu.",
        screen: '/kich-hoat',
        details: ['Mật khẩu tối thiểu 8 ký tự.', 'Sai mã 5 lần trong 30 phút bị khoá tạm 30 phút.'],
      },
      {
        title: 'Quên mật khẩu / nghỉ việc',
        role: 'Giám đốc',
        action: "'Cấp lại mật khẩu' khi quên; 'Khoá' khi nghỉ việc.",
        screen: '/nhan-su',
        details: ['Cả hai đều phải ghi lý do.', 'Khoá không xoá nhân sự, tài khoản mất quyền ngay.'],
      },
    ]),
  },
]
