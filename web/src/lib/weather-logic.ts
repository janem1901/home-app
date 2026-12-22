// Pure logic for the «Klima» view (CLAUDE.md §4, §7), kept apart from Svelte and Supabase.
import { TIME_ZONE } from './dates'

export type Range = '1h' | '24h' | '7d' | '30d' | '1y'

export const RANGES: { value: Range; label: string }[] = [
  { value: '1h', label: '1h' },
  { value: '24h', label: '24h' },
  { value: '7d', label: '7d' },
  { value: '30d', label: '30d' },
  { value: '1y', label: '1J' },
]

export interface Series {
  resolution: 'raw' | 'hourly' | 'daily'
  t: number[]
  temperature: number[]
  humidity: number[]
  pressure: number[]
}

/** Longest distance between two points that is still drawn as a line, per resolution. */
const MAX_GAP_SECONDS: Record<Series['resolution'], number> = {
  raw: 5 * 60,
  hourly: 2 * 3600,
  daily: 36 * 3600,
}

export interface ChartData {
  t: number[]
  temperature: (number | null)[]
  humidity: (number | null)[]
  pressure: (number | null)[]
}

/**
 * Inserts an empty point after every outage, so the charts show a gap instead of a
 * line across days without data (the station was often offline).
 */
export function withGaps(series: Series): ChartData {
  const maxGap = MAX_GAP_SECONDS[series.resolution]
  const result: ChartData = { t: [], temperature: [], humidity: [], pressure: [] }
  for (let i = 0; i < series.t.length; i++) {
    if (i > 0 && series.t[i] - series.t[i - 1] > maxGap) {
      result.t.push(series.t[i - 1] + 1)
      result.temperature.push(null)
      result.humidity.push(null)
      result.pressure.push(null)
    }
    result.t.push(series.t[i])
    result.temperature.push(series.temperature[i])
    result.humidity.push(series.humidity[i])
    result.pressure.push(series.pressure[i])
  }
  return result
}

export const OFFLINE_AFTER_MS = 15 * 60 * 1000

/** The station counts as offline when the last reading is older than 15 minutes (§4). */
export function isOffline(lastMeasuredAt: string | null, now: Date = new Date()): boolean {
  if (lastMeasuredAt === null) return true
  return now.getTime() - new Date(lastMeasuredAt).getTime() > OFFLINE_AFTER_MS
}

export type StationState = { kind: 'ok' } | { kind: 'sensor' | 'offline'; since: string }

/**
 * Why there are no current readings: the station keeps reporting that its sensor does
 * not answer, or nothing arrives at all. The report is not cleared on recovery, so it
 * only counts while it is recent and there are no recent readings.
 */
export function stationState(lastMeasuredAt: string, sensorErrorAt: string | null, now: Date = new Date()): StationState {
  if (!isOffline(lastMeasuredAt, now)) return { kind: 'ok' }
  if (!isOffline(sensorErrorAt, now)) return { kind: 'sensor', since: lastMeasuredAt }
  const reportedLater = sensorErrorAt !== null && new Date(sensorErrorAt) > new Date(lastMeasuredAt)
  return { kind: 'offline', since: reportedLater ? sensorErrorAt : lastMeasuredAt }
}

const oneDecimal = new Intl.NumberFormat('de-CH', { minimumFractionDigits: 1, maximumFractionDigits: 1 })
const noDecimals = new Intl.NumberFormat('de-CH', { maximumFractionDigits: 0 })

export function formatTemperature(value: number): string {
  return `${oneDecimal.format(value)} °C`
}

export function formatHumidity(value: number): string {
  return `${noDecimals.format(value)} %`
}

export function formatPressure(value: number): string {
  return `${noDecimals.format(value)} hPa`
}

const timeOnly = new Intl.DateTimeFormat('de-CH', { timeZone: TIME_ZONE, hour: '2-digit', minute: '2-digit' })
const dateAndTime = new Intl.DateTimeFormat('de-CH', {
  timeZone: TIME_ZONE,
  day: 'numeric',
  month: 'numeric',
  hour: '2-digit',
  minute: '2-digit',
})
const dateInZurich = new Intl.DateTimeFormat('en-CA', { timeZone: TIME_ZONE })

/** "21:05" for today, otherwise "10.11., 09:42". */
export function formatReadingTime(iso: string, now: Date = new Date()): string {
  const date = new Date(iso)
  return dateInZurich.format(date) === dateInZurich.format(now) ? timeOnly.format(date) : dateAndTime.format(date)
}

const axisTime = new Intl.DateTimeFormat('de-CH', { timeZone: TIME_ZONE, hour: '2-digit', minute: '2-digit' })
const axisDay = new Intl.DateTimeFormat('de-CH', { timeZone: TIME_ZONE, day: 'numeric', month: 'numeric' })
const axisMonth = new Intl.DateTimeFormat('de-CH', { timeZone: TIME_ZONE, month: 'short' })

/** Label of a time axis tick (unix seconds), depending on the visible span. */
export function formatAxisTime(seconds: number, spanSeconds: number): string {
  const date = new Date(seconds * 1000)
  if (spanSeconds <= 2 * 86400) return axisTime.format(date)
  if (spanSeconds <= 90 * 86400) return axisDay.format(date)
  return axisMonth.format(date)
}

/** Label of the hovered point in the legend. */
export function formatPointTime(seconds: number, resolution: Series['resolution']): string {
  const date = new Date(seconds * 1000)
  return resolution === 'daily' ? axisDay.format(date) : dateAndTime.format(date)
}
