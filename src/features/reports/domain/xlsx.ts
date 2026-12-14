/**
 * Bộ tạo file Excel (.xlsx) tối giản, không cần thư viện: nhiều trang tính, kiểu ô (màu, kẻ bảng, số, ngày),
 * độ rộng cột, dòng tiêu đề cố định, bộ lọc, gộp ô. Thuần (AGENTS 3): chỉ dùng node:zlib.
 */
import { deflateRawSync } from 'node:zlib'

/** Số thứ tự kiểu ô, khớp bảng `STYLES` bên dưới. */
export const ST = {
  base: 0,
  title: 1,
  subtitle: 2,
  header: 3,
  text: 4,
  int: 5,
  money: 6,
  datetime: 7,
  label: 8,
  moneyBold: 9,
  badText: 10,
  badInt: 11,
  badMoney: 12,
  badDatetime: 13,
  totalText: 14,
  totalInt: 15,
  totalMoney: 16,
  section: 17,
  wrapText: 18,
} as const

export type XCell =
  | { t: 's'; v: string; s?: number }
  | { t: 'n'; v: number; s?: number }
  | { t: 'd'; v: Date | string | null; s?: number }
  | null

export type XSheet = {
  name: string
  rows: XCell[][]
  /** Độ rộng từng cột (ký tự). */
  widths?: number[]
  /** Số dòng cố định ở trên cùng. */
  freezeRows?: number
  /** Vùng lọc, VD "A1:V500". */
  autoFilter?: string
  /** Vùng gộp ô, VD ["A1:E1"]. */
  merges?: string[]
  /** Chiều cao riêng từng dòng (1-based). */
  heights?: Record<number, number>
}

const PURPLE = 'FF3B0764'
const GOLD = 'FFFDE68A'
const SOFT = 'FFF3E8FF'
const RED = 'FFFEE2E2'

const NUMFMTS =
  '<numFmts count="2"><numFmt numFmtId="164" formatCode="#,##0"/><numFmt numFmtId="165" formatCode="dd/mm/yyyy\\ hh:mm"/></numFmts>'
const FONTS =
  '<fonts count="7">' +
  '<font><sz val="11"/><name val="Calibri"/></font>' + // 0
  '<font><b/><sz val="16"/><color rgb="FFFDE68A"/><name val="Calibri"/></font>' + // 1 tiêu đề
  '<font><i/><sz val="11"/><color rgb="FF475569"/><name val="Calibri"/></font>' + // 2 phụ đề
  '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>' + // 3 tiêu đề cột
  '<font><b/><sz val="11"/><name val="Calibri"/></font>' + // 4 đậm
  '<font><b/><sz val="13"/><color rgb="FF3B0764"/><name val="Calibri"/></font>' + // 5 tiêu đề mục
  '<font><sz val="11"/><color rgb="FF9F1239"/><name val="Calibri"/></font>' + // 6 đơn hủy
  '</fonts>'
const fill = (rgb: string) =>
  `<fill><patternFill patternType="solid"><fgColor rgb="${rgb}"/><bgColor indexed="64"/></patternFill></fill>`
const FILLS = `<fills count="6"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>${fill(PURPLE)}${fill(SOFT)}${fill(RED)}${fill(GOLD)}</fills>`
const side = (n: string) => `<${n} style="thin"><color rgb="FFCBD5E1"/></${n}>`
const BORDERS = `<borders count="3"><border><left/><right/><top/><bottom/><diagonal/></border><border>${side('left')}${side('right')}${side('top')}${side('bottom')}<diagonal/></border><border><left/><right/><top/><bottom style="medium"><color rgb="FF3B0764"/></bottom><diagonal/></border></borders>`

// [numFmt, font, fill, border, canh lề]
type Xf = [number, number, number, number, string?]
const STYLE_DEFS: Xf[] = [
  [0, 0, 0, 0], // 0 base
  [0, 1, 2, 0, '<alignment vertical="center"/>'], // 1 title
  [0, 2, 0, 0], // 2 subtitle
  [0, 3, 2, 1, '<alignment horizontal="center" vertical="center" wrapText="1"/>'], // 3 header
  [0, 0, 0, 1, '<alignment vertical="center"/>'], // 4 text
  [164, 0, 0, 1, '<alignment horizontal="right" vertical="center"/>'], // 5 int
  [164, 0, 0, 1, '<alignment horizontal="right" vertical="center"/>'], // 6 money
  [165, 0, 0, 1, '<alignment horizontal="center" vertical="center"/>'], // 7 datetime
  [0, 4, 3, 1, '<alignment vertical="center"/>'], // 8 label
  [164, 4, 0, 1, '<alignment horizontal="right" vertical="center"/>'], // 9 money bold
  [0, 6, 4, 1, '<alignment vertical="center"/>'], // 10 bad text
  [164, 6, 4, 1, '<alignment horizontal="right" vertical="center"/>'], // 11 bad int
  [164, 6, 4, 1, '<alignment horizontal="right" vertical="center"/>'], // 12 bad money
  [165, 6, 4, 1, '<alignment horizontal="center" vertical="center"/>'], // 13 bad datetime
  [0, 4, 5, 1, '<alignment vertical="center"/>'], // 14 total text
  [164, 4, 5, 1, '<alignment horizontal="right" vertical="center"/>'], // 15 total int
  [164, 4, 5, 1, '<alignment horizontal="right" vertical="center"/>'], // 16 total money
  [0, 5, 0, 2, '<alignment vertical="center"/>'], // 17 section
  [0, 0, 0, 1, '<alignment vertical="top" wrapText="1"/>'], // 18 wrap text
]
const xf = ([n, f, fi, b, al]: Xf) =>
  `<xf numFmtId="${n}" fontId="${f}" fillId="${fi}" borderId="${b}" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"${al ? ' applyAlignment="1">' + al + '</xf>' : '/>'}`
const STYLES_XML =
  '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' +
  NUMFMTS +
  FONTS +
  FILLS +
  BORDERS +
  '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>' +
  `<cellXfs count="${STYLE_DEFS.length}">${STYLE_DEFS.map(xf).join('')}</cellXfs>` +
  '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>'

/** Xoá ký tự điều khiển XML không hợp lệ, rồi thoát ký tự đặc biệt. */
export function xmlText(s: string): string {
  let clean = ''
  for (const ch of s) {
    const c = ch.charCodeAt(0)
    if (c < 32 && c !== 9 && c !== 10 && c !== 13) continue
    clean += ch
  }
  return clean.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')
}

export function colName(i: number): string {
  let n = i + 1
  let s = ''
  while (n > 0) {
    const r = (n - 1) % 26
    s = String.fromCharCode(65 + r) + s
    n = Math.floor((n - 1) / 26)
  }
  return s
}

const VN_OFFSET_MS = 7 * 3600 * 1000
/** Ngày giờ → số serial Excel, theo GIỜ VIỆT NAM (Excel không có múi giờ). */
export function excelSerial(d: Date | string): number | null {
  const t = typeof d === 'string' ? new Date(d).getTime() : d.getTime()
  if (!Number.isFinite(t)) return null
  return (t + VN_OFFSET_MS) / 86_400_000 + 25569
}

function sheetXml(sh: XSheet): string {
  const cols = sh.widths?.length
    ? `<cols>${sh.widths.map((w, i) => `<col min="${i + 1}" max="${i + 1}" width="${w}" customWidth="1"/>`).join('')}</cols>`
    : ''
  const view = sh.freezeRows
    ? `<sheetViews><sheetView workbookViewId="0" showGridLines="0"><pane ySplit="${sh.freezeRows}" topLeftCell="A${sh.freezeRows + 1}" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>`
    : '<sheetViews><sheetView workbookViewId="0" showGridLines="0"/></sheetViews>'
  const rows = sh.rows
    .map((row, ri) => {
      const r = ri + 1
      const cells = row
        .map((c, ci) => {
          if (!c) return ''
          const ref = `${colName(ci)}${r}`
          const s = c.s ?? 0
          if (c.t === 'n') return `<c r="${ref}" s="${s}"><v>${Number.isFinite(c.v) ? c.v : 0}</v></c>`
          if (c.t === 'd') {
            const n = c.v == null || c.v === '' ? null : excelSerial(c.v)
            return n === null ? `<c r="${ref}" s="${s}"/>` : `<c r="${ref}" s="${s}"><v>${n}</v></c>`
          }
          return `<c r="${ref}" s="${s}" t="inlineStr"><is><t xml:space="preserve">${xmlText(c.v)}</t></is></c>`
        })
        .join('')
      const h = sh.heights?.[r]
      return `<row r="${r}"${h ? ` ht="${h}" customHeight="1"` : ''}>${cells}</row>`
    })
    .join('')
  const filter = sh.autoFilter ? `<autoFilter ref="${sh.autoFilter}"/>` : ''
  const merges = sh.merges?.length
    ? `<mergeCells count="${sh.merges.length}">${sh.merges.map((m) => `<mergeCell ref="${m}"/>`).join('')}</mergeCells>`
    : ''
  return (
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' +
    `${view}<sheetFormatPr defaultRowHeight="18"/>${cols}<sheetData>${rows}</sheetData>${filter}${merges}` +
    '<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/><pageSetup orientation="landscape" fitToHeight="0"/></worksheet>'
  )
}

// ---------- ZIP tối giản (deflate) ----------
const CRC_TABLE = (() => {
  const t = new Uint32Array(256)
  for (let n = 0; n < 256; n++) {
    let c = n
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    t[n] = c >>> 0
  }
  return t
})()
export function crc32(buf: Uint8Array): number {
  let c = 0xffffffff
  for (let i = 0; i < buf.length; i++) c = (CRC_TABLE[(c ^ (buf[i] as number)) & 0xff] as number) ^ (c >>> 8)
  return (c ^ 0xffffffff) >>> 0
}

function zip(files: { name: string; data: Uint8Array }[], now: Date): Uint8Array {
  const dosTime = (now.getUTCHours() << 11) | (now.getUTCMinutes() << 5) | (now.getUTCSeconds() >> 1)
  const dosDate =
    ((Math.max(now.getUTCFullYear(), 1980) - 1980) << 9) | ((now.getUTCMonth() + 1) << 5) | now.getUTCDate()
  const enc = new TextEncoder()
  const parts: Uint8Array[] = []
  const central: Uint8Array[] = []
  let offset = 0
  const u16 = (v: number) => [v & 0xff, (v >>> 8) & 0xff]
  const u32 = (v: number) => [v & 0xff, (v >>> 8) & 0xff, (v >>> 16) & 0xff, (v >>> 24) & 0xff]
  for (const f of files) {
    const name = enc.encode(f.name)
    const comp = deflateRawSync(f.data)
    const crc = crc32(f.data)
    const local = Uint8Array.from([
      ...u32(0x04034b50),
      ...u16(20),
      ...u16(0x0800),
      ...u16(8),
      ...u16(dosTime),
      ...u16(dosDate),
      ...u32(crc),
      ...u32(comp.length),
      ...u32(f.data.length),
      ...u16(name.length),
      ...u16(0),
    ])
    parts.push(local, name, comp)
    central.push(
      Uint8Array.from([
        ...u32(0x02014b50),
        ...u16(20),
        ...u16(20),
        ...u16(0x0800),
        ...u16(8),
        ...u16(dosTime),
        ...u16(dosDate),
        ...u32(crc),
        ...u32(comp.length),
        ...u32(f.data.length),
        ...u16(name.length),
        ...u16(0),
        ...u16(0),
        ...u16(0),
        ...u16(0),
        ...u32(0),
        ...u32(offset),
      ]),
      name,
    )
    offset += local.length + name.length + comp.length
  }
  const cdSize = central.reduce((a, b) => a + b.length, 0)
  const end = Uint8Array.from([
    ...u32(0x06054b50),
    ...u16(0),
    ...u16(0),
    ...u16(files.length),
    ...u16(files.length),
    ...u32(cdSize),
    ...u32(offset),
    ...u16(0),
  ])
  const all = [...parts, ...central, end]
  const out = new Uint8Array(all.reduce((a, b) => a + b.length, 0))
  let p = 0
  for (const a of all) {
    out.set(a, p)
    p += a.length
  }
  return out
}

/** Tên trang tính hợp lệ: ≤ 31 ký tự, không chứa : \ / ? * [ ]. */
export const sheetName = (s: string) => s.replace(/[:\\/?*[\]]/g, ' ').slice(0, 31)

export function buildXlsx(sheets: XSheet[], now: Date = new Date()): Uint8Array {
  const enc = new TextEncoder()
  const ns = 'xmlns="http://schemas.openxmlformats.org/package/2006/relationships"'
  const files: { name: string; data: Uint8Array }[] = [
    {
      name: '[Content_Types].xml',
      data: enc.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>' +
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>' +
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>' +
          sheets
            .map(
              (_, i) =>
                `<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`,
            )
            .join('') +
          '</Types>',
      ),
    },
    {
      name: '_rels/.rels',
      data: enc.encode(
        `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships ${ns}><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>`,
      ),
    },
    {
      name: 'xl/workbook.xml',
      data: enc.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>' +
          sheets
            .map(
              (s, i) => `<sheet name="${xmlText(sheetName(s.name))}" sheetId="${i + 1}" r:id="rId${i + 1}"/>`,
            )
            .join('') +
          '</sheets></workbook>',
      ),
    },
    {
      name: 'xl/_rels/workbook.xml.rels',
      data: enc.encode(
        `<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships ${ns}>` +
          sheets
            .map(
              (_, i) =>
                `<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>`,
            )
            .join('') +
          `<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>`,
      ),
    },
    { name: 'xl/styles.xml', data: enc.encode(STYLES_XML) },
    ...sheets.map((s, i) => ({ name: `xl/worksheets/sheet${i + 1}.xml`, data: enc.encode(sheetXml(s)) })),
  ]
  return zip(files, now)
}
