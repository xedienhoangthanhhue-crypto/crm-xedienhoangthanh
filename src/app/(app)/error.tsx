'use client'

/**
 * Lớp dự phòng: lỗi bất ngờ (thường là mất 4G) không văng màn trắng tiếng Anh. Không ghi chi tiết lỗi ra log (AGENTS 9).
 * Next.js 16.3+ truyền `retry` (tải lại dữ liệu rồi vẽ lại) — xem node_modules/next/dist/docs/.../error.md.
 * Phòng xa: thiếu `retry` thì tải lại cả trang.
 */
export default function AppError({ retry }: { error: unknown; retry?: () => void }) {
  return (
    <div className="max-w-md mx-auto mt-10 rounded-2xl border border-amber-300 bg-amber-50 p-5 text-center space-y-3">
      <div className="text-3xl">📶</div>
      <h2 className="text-lg font-extrabold text-amber-900">Chưa tải được màn hình</h2>
      <p className="text-sm text-amber-900">
        Thường do mất mạng hoặc sóng yếu. Kiểm tra 4G/wifi rồi bấm Thử lại. Việc đã lưu trước đó vẫn còn.
      </p>
      <button
        type="button"
        onClick={() => (typeof retry === 'function' ? retry() : window.location.reload())}
        className="w-full py-4 rounded-2xl bg-imperial-700 text-white text-lg font-extrabold"
      >
        🔄 Thử lại
      </button>
    </div>
  )
}
