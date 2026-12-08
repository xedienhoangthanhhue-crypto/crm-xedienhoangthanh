'use client'

import { useState, useTransition } from 'react'
import { mfaEnrollAction, mfaVerifyAction } from '../mfa-actions'

type Setup = { factorId: string; qr: string; secret: string }

const card = 'bg-white rounded-2xl border border-slate-200 p-5 max-w-md space-y-4 text-sm'
const button = 'w-full py-2.5 rounded-lg font-bold text-imperial-900 gold-gradient disabled:opacity-60'

export function MfaPanel({ factorId, verified }: { factorId: string | null; verified: boolean }) {
  const [setup, setSetup] = useState<Setup | null>(null)
  const [code, setCode] = useState('')
  const [message, setMessage] = useState('')
  const [pending, start] = useTransition()
  const activeFactor = factorId ?? setup?.factorId ?? null

  function enroll() {
    setMessage('')
    start(async () => {
      const res = await mfaEnrollAction()
      if (res.ok) setSetup(res.data)
      else setMessage(res.error)
    })
  }

  function verify(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault()
    setMessage('')
    start(async () => {
      const res = await mfaVerifyAction({ factorId: activeFactor, code })
      if (res.ok) {
        setSetup(null)
        setCode('')
      } else setMessage(res.error)
    })
  }

  if (verified) {
    return (
      <div className={card}>
        <h3 className="font-bold text-emerald-700">✅ Phiên này đã xác thực 2 lớp</h3>
        <p className="text-slate-600">
          Bạn dùng được các thao tác nhạy cảm theo quyền của mình. Đăng xuất rồi đăng nhập lại thì phải nhập
          mã một lần nữa.
        </p>
      </div>
    )
  }

  return (
    <div className={card}>
      <h3 className="font-bold text-slate-900">Xác thực 2 lớp (MFA)</h3>
      <p className="text-slate-600">
        Cần cho thao tác nhạy cảm: đổi phân quyền, sửa giá, đổi tài khoản ngân hàng, xuất file, mở lại ca.
      </p>

      {!factorId && !setup && (
        <>
          <p className="text-slate-600">
            Cài ứng dụng <b>Google Authenticator</b> hoặc <b>Microsoft Authenticator</b> trên điện thoại, rồi
            bấm nút dưới.
          </p>
          <button type="button" onClick={enroll} disabled={pending} className={button}>
            Đăng ký điện thoại
          </button>
        </>
      )}

      {setup && (
        <div className="space-y-2">
          <p className="text-slate-600">Mở ứng dụng, bấm dấu +, chọn quét mã QR:</p>
          {/* biome-ignore lint/performance/noImgElement: ảnh QR là data URI, không qua next/image */}
          <img src={setup.qr} alt="Mã QR đăng ký xác thực" width={200} height={200} className="mx-auto" />
          <details className="text-xs text-slate-500">
            <summary>Không quét được? Nhập khoá bằng tay</summary>
            <code className="block break-all select-all mt-1">{setup.secret}</code>
          </details>
          <p className="text-xs text-rose-700">Không chụp màn hình hay gửi mã này cho ai.</p>
        </div>
      )}

      {activeFactor && (
        <form onSubmit={verify} className="space-y-3">
          <div>
            <label htmlFor="totp" className="block text-xs font-semibold text-slate-700 mb-1">
              Mã 6 số trong ứng dụng
            </label>
            <input
              id="totp"
              value={code}
              onChange={(e) => setCode(e.target.value.replace(/[^0-9]/g, ''))}
              inputMode="numeric"
              autoComplete="one-time-code"
              maxLength={6}
              required
              className="w-full px-3 py-2.5 rounded-lg border border-slate-300 text-lg tracking-widest text-center"
            />
          </div>
          <button type="submit" disabled={pending || code.length !== 6} className={button}>
            {pending ? 'Đang kiểm tra…' : 'Xác nhận'}
          </button>
        </form>
      )}

      {factorId && (
        <p className="text-xs text-slate-500">Mất điện thoại: liên hệ người quản trị hệ thống để gỡ.</p>
      )}
      {message && (
        <p role="alert" className="text-sm text-rose-700">
          {message}
        </p>
      )}
    </div>
  )
}
