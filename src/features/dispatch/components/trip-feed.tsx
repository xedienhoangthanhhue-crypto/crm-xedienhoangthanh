'use client'

import { hhmmVn, minutesSince, type TripFeedRow, tripOutcome } from '../domain/dispatch'
import { useNow } from './use-board-live'

const TONE: Record<string, string> = {
  run: 'bg-blue-100 text-blue-800',
  ok: 'bg-emerald-100 text-emerald-800',
  grace: 'bg-slate-100 text-slate-700',
  paid: 'bg-emerald-100 text-emerald-800',
  waived: 'bg-rose-100 text-rose-800',
  pending: 'bg-amber-200 text-amber-900',
  rejected: 'bg-rose-200 text-rose-900',
}

/**
 * Bảng tin chuyến (thay nhóm Zalo): ai có quyền cũng thấy xe nào đón lúc mấy giờ, trả lúc mấy giờ,
 * quá bao nhiêu phút và kết quả bù giờ — để kiểm tra chéo, không riêng quầy bán vé biết.
 */
export function TripFeed({
  nowMs,
  rows,
  canDecide = false,
}: {
  nowMs: number
  rows: TripFeedRow[]
  canDecide?: boolean
}) {
  const now = useNow(nowMs)
  return (
    <div className="bg-white rounded-xl p-4 border border-slate-200 shadow-xs">
      <h3 className="text-sm font-bold text-slate-900">📋 Bảng tin chuyến hôm nay</h3>
      <p className="text-xs text-slate-500 mb-3">
        Giờ trả là giờ máy chủ ghi khi lái xe gửi ảnh — quầy không sửa được. Chuyến bị miễn tô đỏ.
      </p>
      {rows.length === 0 ? (
        <div className="p-4 text-center bg-slate-50 border border-slate-200 rounded-xl text-xs text-slate-500">
          Chưa có chuyến nào hôm nay.
        </div>
      ) : (
        <div className="space-y-2">
          {rows.map((r) => {
            const o = tripOutcome(r, now)
            const back = r.dropoffAt ?? r.endedAt
            const total = back
              ? Math.max(0, Math.ceil((Date.parse(back) - Date.parse(r.startedAt)) / 60000))
              : null
            return (
              <div
                key={r.code}
                className={`p-3 rounded-lg border text-xs ${o.tone === 'waived' || o.tone === 'rejected' ? 'border-rose-300 bg-rose-50/60' : o.tone === 'pending' ? 'border-amber-400 bg-amber-50' : r.pickupViaGallery ? 'border-violet-500 border-dashed bg-violet-50' : 'border-slate-200'}`}
              >
                <div className="flex flex-wrap items-center gap-2">
                  <span className="px-2 py-0.5 rounded bg-blue-600 text-white font-bold">
                    Xe {r.cars || '—'}
                  </span>
                  <span className="font-bold text-imperial-800">{r.code}</span>
                  <span className="text-slate-600">
                    {r.routeName.replace(/\s*\(.*\)\s*$/, '')} · {r.guests} khách
                    {r.drivers ? ` · 🧑‍✈️ ${r.drivers}` : ''}
                  </span>
                </div>
                <div className="mt-1 text-slate-700">
                  Đón <b>{hhmmVn(Date.parse(r.startedAt))}</b>
                  {back ? (
                    <>
                      {' '}
                      → Trả <b>{hhmmVn(Date.parse(back))}</b>
                      {r.dropoffAt ? ' (theo ảnh lái xe)' : ' (quầy bấm XE VỀ, chưa có ảnh)'}
                      {total !== null ? ` · ${total} phút` : ''}
                    </>
                  ) : (
                    <> · chưa trả khách ({minutesSince(r.startedAt, now)} phút)</>
                  )}
                  {r.planned ? ` · gói ${r.planned} phút` : ''}
                  {r.dropoffPlace ? (
                    <>
                      {' '}
                      · 📍 trả tại <b>{r.dropoffPlace}</b>
                    </>
                  ) : null}
                </div>
                <div className="mt-1 flex flex-wrap items-center gap-2">
                  <span className={`px-2 py-0.5 rounded font-bold ${TONE[o.tone]}`}>{o.text}</span>
                  {r.pickupViaGallery ? (
                    <span className="px-2 py-0.5 rounded bg-violet-600 text-white font-bold">
                      📷 Nhận chuyến bằng ảnh thư viện
                      {r.pickupScannedAt ? ` lúc ${hhmmVn(Date.parse(r.pickupScannedAt))}` : ''}
                    </span>
                  ) : r.pickupScannedAt ? (
                    <span className="text-emerald-700 font-semibold">
                      ✅ Đã quét vé lúc {hhmmVn(Date.parse(r.pickupScannedAt))}
                    </span>
                  ) : r.groupAcceptedAt ? (
                    <span className="text-emerald-700 font-semibold">
                      👥 Đi cùng đoàn, nhận chuyến lúc {hhmmVn(Date.parse(r.groupAcceptedAt))}
                    </span>
                  ) : r.pickupSkipReason ? (
                    <span className="px-2 py-0.5 rounded bg-amber-200 text-amber-900 font-bold">
                      ⚠ Chạy không quét vé: {r.pickupSkipReason}
                    </span>
                  ) : r.pickupPhotoAt ? (
                    <span className="text-slate-500">
                      🎫 Ảnh vé lúc {hhmmVn(Date.parse(r.pickupPhotoAt))}
                    </span>
                  ) : r.pickupRequired ? (
                    <span className="px-2 py-0.5 rounded bg-amber-200 text-amber-900 font-bold">
                      ⚠ Chưa quét vé
                    </span>
                  ) : null}
                  {r.status === 'Hoàn tất' && r.by ? (
                    <span className="text-slate-500">Quầy bấm XE VỀ: {r.by}</span>
                  ) : null}
                  {o.tone === 'pending' ? (
                    canDecide ? (
                      <a
                        href="#cho-duyet"
                        className="px-3 py-1 rounded-lg bg-amber-500 text-white font-bold no-underline"
                      >
                        ⬆ Duyệt / từ chối ở khung trên
                      </a>
                    ) : (
                      <span className="text-amber-800 font-semibold">
                        Chờ điều hành / giám đốc duyệt (tài khoản này không có quyền duyệt)
                      </span>
                    )
                  ) : null}
                  {o.tone === 'waived' || o.tone === 'pending' || o.tone === 'rejected' ? (
                    <span className="font-semibold text-rose-700">
                      Lý do: {r.reason || 'chưa có'}
                      {r.waiveBy ? ` · người xin: ${r.waiveBy}` : ''}
                      {r.waiveDecidedBy ? ` · người duyệt: ${r.waiveDecidedBy}` : ''}
                    </span>
                  ) : null}
                </div>
              </div>
            )
          })}
        </div>
      )}
    </div>
  )
}
