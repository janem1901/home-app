// Calendar dates as ISO strings (YYYY-MM-DD) in Europe/Zurich, weeks starting on Monday
// (CLAUDE.md §10). Date-only values are handled in UTC to avoid daylight-saving shifts.

export const TIME_ZONE = 'Europe/Zurich'

const isoInZurich = new Intl.DateTimeFormat('en-CA', {
  timeZone: TIME_ZONE,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
})

/** Today's date in Zurich, e.g. "2026-12-12". */
export function todayIso(now: Date = new Date()): string {
  return isoInZurich.format(now)
}

function toUtcDate(iso: string): Date {
  const [year, month, day] = iso.split('-').map(Number)
  return new Date(Date.UTC(year, month - 1, day))
}

function fromUtcDate(date: Date): string {
  return date.toISOString().slice(0, 10)
}

export function addDays(iso: string, days: number): string {
  const date = toUtcDate(iso)
  date.setUTCDate(date.getUTCDate() + days)
  return fromUtcDate(date)
}

/** Monday of the week containing the given date. */
export function mondayOf(iso: string): string {
  const weekday = (toUtcDate(iso).getUTCDay() + 6) % 7 // Monday = 0
  return addDays(iso, -weekday)
}

/** The seven dates Monday to Sunday starting at the given Monday. */
export function weekDays(monday: string): string[] {
  return Array.from({ length: 7 }, (_, index) => addDays(monday, index))
}

/** Difference in days between two dates (b - a). */
export function daysBetween(a: string, b: string): number {
  return Math.round((toUtcDate(b).getTime() - toUtcDate(a).getTime()) / 86_400_000)
}

const weekdayShort = new Intl.DateTimeFormat('de-CH', { timeZone: 'UTC', weekday: 'short' })
const dayMonth = new Intl.DateTimeFormat('de-CH', { timeZone: 'UTC', day: 'numeric', month: 'numeric' })
const dayMonthYear = new Intl.DateTimeFormat('de-CH', {
  timeZone: 'UTC',
  day: 'numeric',
  month: 'long',
  year: 'numeric',
})

/** "Mo, 14.12." */
export function formatDayShort(iso: string): string {
  const date = toUtcDate(iso)
  return `${weekdayShort.format(date).replace('.', '')}, ${dayMonth.format(date)}`
}

/** "Heute", "Morgen", "Gestern" or "Mo, 14.12." */
export function formatRelativeDay(iso: string, today: string): string {
  switch (daysBetween(today, iso)) {
    case 0:
      return 'Heute'
    case 1:
      return 'Morgen'
    case -1:
      return 'Gestern'
    default:
      return formatDayShort(iso)
  }
}

/** "14.–20. Dezember 2026" or "28. Dezember 2026 – 3. Januar 2027" */
export function formatWeekRange(monday: string): string {
  const sunday = addDays(monday, 6)
  const start = toUtcDate(monday)
  const end = toUtcDate(sunday)
  if (start.getUTCMonth() === end.getUTCMonth()) {
    return `${start.getUTCDate()}.–${dayMonthYear.format(end)}`
  }
  return `${dayMonthYear.format(start)} – ${dayMonthYear.format(end)}`
}
