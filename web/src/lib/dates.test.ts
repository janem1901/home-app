import { describe, expect, it } from 'vitest'
import {
  addDays,
  daysBetween,
  formatDayShort,
  formatRelativeDay,
  formatWeekRange,
  mondayOf,
  todayIso,
  weekDays,
} from './dates'

describe('todayIso', () => {
  it('uses the date in Zurich, not in UTC', () => {
    // 23:30 UTC on 12 Dec is already 13 Dec in Zurich (UTC+1).
    expect(todayIso(new Date('2026-12-12T23:30:00Z'))).toBe('2026-12-13')
    // 22:30 UTC on 1 Jul is already 2 Jul in Zurich (UTC+2).
    expect(todayIso(new Date('2026-07-01T22:30:00Z'))).toBe('2026-07-02')
  })
})

describe('week calculation', () => {
  it('starts weeks on Monday', () => {
    expect(mondayOf('2026-12-12')).toBe('2026-12-07') // Saturday
    expect(mondayOf('2026-12-13')).toBe('2026-12-07') // Sunday
    expect(mondayOf('2026-12-14')).toBe('2026-12-14') // Monday
  })

  it('lists Monday to Sunday, also across a month and year end', () => {
    expect(weekDays('2026-12-28')).toEqual([
      '2026-12-28', '2026-12-29', '2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02', '2027-01-03',
    ])
  })

  it('is not affected by daylight saving time', () => {
    expect(addDays('2026-03-28', 1)).toBe('2026-03-29')
    expect(addDays('2026-10-25', 1)).toBe('2026-10-26')
    expect(daysBetween('2026-03-28', '2026-03-30')).toBe(2)
  })
})

describe('formatting (de-CH)', () => {
  it('formats short days', () => {
    expect(formatDayShort('2026-12-14')).toBe('Mo, 14.12.')
  })

  it('names nearby days', () => {
    expect(formatRelativeDay('2026-12-12', '2026-12-12')).toBe('Heute')
    expect(formatRelativeDay('2026-12-13', '2026-12-12')).toBe('Morgen')
    expect(formatRelativeDay('2026-12-11', '2026-12-12')).toBe('Gestern')
    expect(formatRelativeDay('2026-12-20', '2026-12-12')).toBe('So, 20.12.')
  })

  it('formats week ranges', () => {
    expect(formatWeekRange('2026-12-14')).toBe('14.–20. Dezember 2026')
    expect(formatWeekRange('2026-12-28')).toBe('28. Dezember 2026 – 3. Januar 2027')
  })
})
