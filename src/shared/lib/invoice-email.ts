import { z } from 'zod'

/** Email khách nhận hóa đơn (không bắt buộc). Một luật cho bán vé, bù giờ và màn kế toán; máy chủ kiểm lại cùng mẫu. */
export const optionalInvoiceEmail = z
  .string()
  .trim()
  .max(120, 'Email nhận hóa đơn quá dài')
  .optional()
  .refine((v) => !v || /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v), 'Email nhận hóa đơn sai định dạng')
