import { describe, expect, it } from 'vitest'
import {
  blockReason,
  canReconcile,
  itemsTotal,
  matchRow,
  methodGroup,
  type TxOrder,
  toNumber,
  toQty,
} from './finance'

const o = (over: Partial<TxOrder> = {}): TxOrder => ({
  code: 'HD-1',
  createdAt: '2026-12-05T01:00:00Z',
  routeName: 'T02',
  amount: 300000,
  overtime: 0,
  method: 'Tiền mặt',
  paid: true,
  status: 'Hoàn tất',
  reconciled: false,
  mine: true,
  source: '',
  ctv: '',
  counter: '',
  commission: 0,
  waivePending: false,
  otPending: false,
  ...over,
})

describe('đối soát', () => {
  it('tiền mặt gồm cả lái xe thu', () => {
    expect(methodGroup('Tiền mặt (lái xe thu)')).toBe('cash')
    expect(methodGroup('Chuyển khoản QR')).toBe('transfer')
    expect(methodGroup('Ví MoMo')).toBe('wallet')
  })
  it('đã thu là đối soát được, trừ đơn hủy / chờ duyệt', () => {
    expect(canReconcile(o())).toBe(true)
    expect(canReconcile(o({ paid: false }))).toBe(false)
    expect(canReconcile(o({ status: 'Chờ điều xe' }))).toBe(true)
    expect(canReconcile(o({ status: 'Hủy' }))).toBe(false)
    expect(canReconcile(o({ waivePending: true }))).toBe(false)
    expect(canReconcile(o({ otPending: true }))).toBe(false)
    expect(canReconcile(o({ reconciled: true }))).toBe(false)
  })
  it('lý do chưa đối soát được', () => {
    expect(blockReason(o({ paid: false }))).toBe('Chưa thu tiền')
    expect(blockReason(o({ status: 'Hủy' }))).toBe('Đã hủy')
    expect(blockReason(o())).toBe('')
  })
  it('lọc theo cách trả và trạng thái', () => {
    expect(matchRow(o(), 'transfer', 'ALL')).toBe(false)
    expect(matchRow(o(), 'cash', 'pending')).toBe(true)
    expect(matchRow(o({ reconciled: true }), 'ALL', 'pending')).toBe(false)
    expect(matchRow(o({ reconciled: true }), 'ALL', 'done')).toBe(true)
  })
})

describe('phiếu chi tạm tính', () => {
  it('cộng SL × đơn giá, không âm', () => {
    expect(
      itemsTotal([
        { qty: 10, price: 3500 },
        { qty: 1, price: 5000 },
      ]),
    ).toBe(40000)
    expect(itemsTotal([{ qty: -2, price: 1000 }])).toBe(0)
  })
  it('đọc số kiểu Việt Nam', () => {
    expect(toNumber('3.500')).toBe(3500)
    expect(toNumber('2,5')).toBe(2.5)
    expect(toNumber('abc')).toBe(0)
  })
  it('số lượng thập phân: 1.5 và 1,5 đều là một rưỡi (QA-005)', () => {
    expect(toQty('1.5')).toBe(1.5)
    expect(toQty('1,5')).toBe(1.5)
    expect(toQty(' 3 ')).toBe(3)
    expect(toQty('-2')).toBe(0)
    expect(toQty('abc')).toBe(0)
  })
})
