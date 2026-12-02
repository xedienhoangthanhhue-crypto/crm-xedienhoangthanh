'use client'

import Link from 'next/link'
import { useState, useTransition } from 'react'
import { vi } from '@/shared/i18n/vi'
import { activateAction, loginAction } from '../actions'

const input = 'w-full px-3 py-2.5 rounded-lg border border-slate-300'
const label = 'block text-xs font-semibold text-slate-700 mb-1'
const submit = 'w-full py-2.5 rounded-lg font-bold text-imperial-900 gold-gradient disabled:opacity-60'

export function AuthCard({ mode }: { mode: 'login' | 'activate' }) {
  const [message, setMessage] = useState('')
  const [pending, start] = useTransition()

  const tab = (active: boolean) =>
    `flex-1 py-2 text-xs font-bold rounded-lg text-center ${active ? 'bg-white shadow text-imperial-800' : 'text-slate-500'}`

  function onSubmit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault()
    const f = new FormData(e.currentTarget)
    const get = (k: string) => String(f.get(k) ?? '')
    setMessage(mode === 'login' ? vi.login.working : vi.login.activating)
    start(async () => {
      const res =
        mode === 'login'
          ? await loginAction({ phone: get('phone'), password: get('password') })
          : await activateAction({
              phone: get('phone'),
              code: get('code'),
              password: get('password'),
              password2: get('password2'),
            })
      if (res && !res.ok) setMessage(res.error)
    })
  }

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center p-4 royal-gradient">
      <div className="bg-white rounded-2xl w-full max-w-sm shadow-2xl overflow-hidden">
        <div className="px-6 pt-6 pb-3 text-center">
          <h1 className="font-serif font-bold text-lg text-imperial-800">{vi.appName}</h1>
          <p className="text-xs text-slate-500">{vi.appTagline}</p>
        </div>
        <div className="px-6">
          <div className="flex gap-1 p-1 rounded-xl bg-slate-100">
            <Link href="/dang-nhap" className={tab(mode === 'login')}>
              {vi.login.tabLogin}
            </Link>
            <Link href="/kich-hoat" className={tab(mode === 'activate')}>
              {vi.login.tabActivate}
            </Link>
          </div>
        </div>
        <form onSubmit={onSubmit} className="px-6 pt-4 space-y-3 text-sm">
          {mode === 'activate' && <p className="text-xs text-slate-500">{vi.login.activateHint}</p>}
          <div>
            <label className={label} htmlFor="phone">
              {vi.login.phone}
            </label>
            <input
              id="phone"
              name="phone"
              type="tel"
              inputMode="numeric"
              autoComplete="username"
              required
              placeholder="0905..."
              className={input}
            />
          </div>
          {mode === 'login' ? (
            <div>
              <label className={label} htmlFor="password">
                {vi.login.password}
              </label>
              <input
                id="password"
                name="password"
                type="password"
                autoComplete="current-password"
                required
                className={input}
              />
            </div>
          ) : (
            <>
              <div>
                <label className={label} htmlFor="code">
                  {vi.login.code}
                </label>
                <input
                  id="code"
                  name="code"
                  type="text"
                  inputMode="numeric"
                  maxLength={6}
                  required
                  className={`${input} tracking-widest`}
                />
              </div>
              <div className="grid grid-cols-2 gap-2">
                <div>
                  <label className={label} htmlFor="password">
                    {vi.login.newPassword}
                  </label>
                  <input
                    id="password"
                    name="password"
                    type="password"
                    autoComplete="new-password"
                    required
                    minLength={8}
                    className={input}
                  />
                </div>
                <div>
                  <label className={label} htmlFor="password2">
                    {vi.login.retype}
                  </label>
                  <input
                    id="password2"
                    name="password2"
                    type="password"
                    autoComplete="new-password"
                    required
                    minLength={8}
                    className={input}
                  />
                </div>
              </div>
            </>
          )}
          <button type="submit" disabled={pending} className={submit}>
            {mode === 'login' ? vi.login.submit : vi.login.activateSubmit}
          </button>
        </form>
        <div className="px-6 pt-3 pb-6">
          <p role="status" className="text-xs min-h-[1rem] text-rose-600">
            {message}
          </p>
        </div>
      </div>
    </div>
  )
}
