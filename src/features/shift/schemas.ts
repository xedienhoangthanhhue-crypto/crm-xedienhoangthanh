import { z } from 'zod'
import type { Board } from './domain/shift'

const person = z.object({
  code: z.string(),
  name: z.string(),
  role: z.string(),
  team: z.string().nullable(),
  vao: z.string().nullable(),
  ra: z.string().nullable(),
  last_kind: z.enum(['vao', 'ra']).nullable(),
  place: z.string().nullable(),
  late_min: z.number(),
  car: z.string().nullable(),
  state: z.string().nullable(),
  trips: z.number(),
})

const board = z.object({
  day: z.string(),
  now: z.string(),
  start: z.string(),
  team: z.string().optional(),
  people: z.array(person),
  cars: z.array(
    z.object({
      code: z.string(),
      status: z.string(),
      driver: z.string().nullable(),
      state: z.string().nullable(),
    }),
  ),
})

export const dayField = z.string().regex(/^\d{4}-\d{2}-\d{2}$/)

export function mapBoard(raw: unknown): Board | null {
  const p = board.safeParse(raw)
  if (!p.success) return null
  const d = p.data
  return {
    day: d.day,
    now: d.now,
    start: d.start,
    team: d.team,
    cars: d.cars,
    people: d.people.map((x) => ({
      code: x.code,
      name: x.name,
      role: x.role,
      team: x.team,
      vao: x.vao,
      ra: x.ra,
      lastKind: x.last_kind,
      place: x.place,
      lateMin: x.late_min,
      car: x.car,
      state: x.state,
      trips: x.trips,
    })),
  }
}
