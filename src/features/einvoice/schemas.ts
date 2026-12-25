import { z } from 'zod'

const taxCode = z
  .string()
  .trim()
  .transform((v) => v.replace(/\s/g, ''))
  .pipe(z.string().regex(/^\d{10}(-\d{3})?$/, 'Mã số thuế phải 10 số (hoặc 10 số - 3 số chi nhánh)'))

export const issueSchema = z.object({
  groupKey: z.string().trim().min(3, 'Chưa chọn đoàn').max(60),
  company: z.string().trim().min(3, 'Nhập tên công ty người mua').max(200),
  taxCode,
  address: z.string().trim().min(3, 'Nhập địa chỉ người mua').max(300),
  email: z
    .string()
    .trim()
    .max(120)
    .optional()
    .refine((v) => !v || /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v), 'Email nhận hóa đơn sai định dạng'),
})

export const settingsSchema = z.object({
  vat: z.number().min(0, 'Thuế suất từ 0 đến 10').max(10, 'Thuế suất từ 0 đến 10'),
  template: z.string().trim().min(1, 'Nhập mẫu số (VD 1/001)').max(20),
  series: z.string().trim().min(1, 'Nhập ký hiệu (VD C26TAA)').max(20),
  sellerName: z.string().trim().min(3, 'Nhập tên bên bán').max(200),
  sellerAddress: z.string().trim().min(3, 'Nhập địa chỉ bên bán').max(300),
})

export const idSchema = z.number().int().positive('Hóa đơn không hợp lệ')

const settingsMap = z.record(z.string(), z.string().nullable())

export const listSchema = z.object({
  settings: settingsMap,
  now: z.string(),
  eligible: z.array(
    z.object({
      group_key: z.string(),
      day: z.string(),
      order_codes: z.array(z.string()),
      company: z.string().nullable(),
      tax_code: z.string().nullable(),
      address: z.string().nullable(),
      total: z.number(),
      guests: z.number(),
    }),
  ),
  invoices: z.array(
    z.object({
      id: z.number(),
      kind: z.enum(['ve', 'bu_gio']).default('ve'),
      group_key: z.string(),
      order_codes: z.array(z.string()),
      status: z.enum(['dang_gui', 'da_phat_hanh', 'chua_co_so', 'khong_ro', 'loi_du_lieu']),
      buyer_company: z.string(),
      buyer_tax_code: z.string().nullable(),
      buyer_address: z.string(),
      buyer_email: z.string().nullable(),
      total_with_tax: z.number(),
      invoice_no: z.string().nullable(),
      reservation_code: z.string().nullable(),
      error_code: z.string().nullable(),
      error_text: z.string().nullable(),
      created_at: z.string(),
      last_sent_at: z.string().nullable(),
      attempts: z.number(),
    }),
  ),
})
export type EinvoiceData = z.infer<typeof listSchema>

export const prepareSchema = z.object({
  id: z.number(),
  transaction_uuid: z.string(),
  vat: z.number(),
  template_code: z.string(),
  series: z.string(),
  invoice_type: z.string(),
  seller_name: z.string(),
  seller_address: z.string(),
  buyer: z.object({
    retail: z.boolean().optional(),
    company: z.string(),
    tax_code: z.string().nullable(),
    address: z.string(),
    email: z.string().nullable(),
  }),
  lines: z.array(
    z.object({
      order_code: z.string(),
      route_name: z.string(),
      ticket: z.number(),
      overtime: z.number(),
      overtime_min: z.number().optional(),
      overtime_name: z.string().nullable().optional(),
      method: z.string(),
    }),
  ),
})

export const recheckSchema = z.object({
  id: z.number(),
  status: z.string(),
  transaction_uuid: z.string(),
  payload: z.record(z.string(), z.unknown()),
  has_payload: z.boolean(),
})

export const getSchema = z.object({
  status: z.string(),
  invoice_no: z.string().nullable(),
  transaction_uuid: z.string(),
  template_code: z.string().nullable(),
})

export const forOrderSchema = z
  .object({
    status: z.string(),
    invoice_no: z.string().nullable(),
    series: z.string().nullable(),
    template: z.string().nullable().optional(),
    vat: z.number().nullable().optional(),
    reservation_code: z.string().nullable(),
  })
  .nullable()
