import { describe, expect, it } from 'vitest'
import {
  formatAxisTime,
  formatHumidity,
  formatPressure,
  formatReadingTime,
  formatTemperature,
  isOffline,
  stationState,
  withGaps,
  type Series,
} from './weather-logic'

describe('withGaps', () => {
  it('breaks the line after an outage', () => {
    const series: Series = {
      resolution: 'raw',
      t: [0, 60, 120, 120 + 3600, 120 + 3660],
      temperature: [20, 20.1, 20.2, 18, 18.1],
      humidity: [50, 50, 50, 55, 55],
      pressure: [960, 960, 960, 961, 961],
    }
    const data = withGaps(series)
    expect(data.t).toEqual([0, 60, 120, 121, 3720, 3780])
    expect(data.temperature).toEqual([20, 20.1, 20.2, null, 18, 18.1])
    expect(data.pressure[3]).toBeNull()
  })

  it('keeps regular hourly and daily data unchanged', () => {
    const hourly: Series = { resolution: 'hourly', t: [0, 3600, 7200], temperature: [1, 2, 3], humidity: [1, 2, 3], pressure: [1, 2, 3] }
    expect(withGaps(hourly).t).toEqual([0, 3600, 7200])
    // a daylight-saving day has 25 hours
    const daily: Series = { resolution: 'daily', t: [0, 90000], temperature: [1, 2], humidity: [1, 2], pressure: [1, 2] }
    expect(withGaps(daily).t).toEqual([0, 90000])
  })
})

describe('isOffline', () => {
  const now = new Date('2026-12-12T20:30:00Z')

  it('is offline after 15 minutes without readings', () => {
    expect(isOffline('2026-12-12T20:20:00Z', now)).toBe(false)
    expect(isOffline('2026-12-12T20:14:00Z', now)).toBe(true)
    expect(isOffline(null, now)).toBe(true)
  })
})

describe('stationState', () => {
  const now = new Date('2026-12-22T20:30:00Z')
  const lastReading = '2026-12-22T18:56:55Z'

  it('is ok with recent readings, whatever was reported before', () => {
    expect(stationState('2026-12-22T20:20:00Z', null, now)).toEqual({ kind: 'ok' })
    expect(stationState('2026-12-22T20:20:00Z', '2026-12-22T20:18:00Z', now)).toEqual({ kind: 'ok' })
  })

  it('blames the sensor while the station keeps reporting it, since the last reading', () => {
    expect(stationState(lastReading, '2026-12-22T20:27:00Z', now)).toEqual({ kind: 'sensor', since: lastReading })
  })

  it('is offline since the last sign of life', () => {
    expect(stationState(lastReading, null, now)).toEqual({ kind: 'offline', since: lastReading })
    expect(stationState(lastReading, '2026-12-21T09:00:00Z', now)).toEqual({ kind: 'offline', since: lastReading })
    expect(stationState(lastReading, '2026-12-22T19:40:00Z', now)).toEqual({ kind: 'offline', since: '2026-12-22T19:40:00Z' })
  })
})

describe('formatting (de-CH)', () => {
  it('formats values with units', () => {
    expect(formatTemperature(21.34)).toBe('21.3 °C')
    expect(formatTemperature(-3)).toBe('-3.0 °C')
    expect(formatHumidity(45.6)).toBe('46 %')
    expect(formatPressure(961.2)).toBe('961 hPa')
  })

  it('shows only the time for readings of today (Zurich)', () => {
    const now = new Date('2026-12-12T20:30:00Z')
    expect(formatReadingTime('2026-12-12T20:05:00Z', now)).toBe('21:05')
    expect(formatReadingTime('2026-11-10T08:42:00Z', now)).toBe('10.11., 09:42')
  })

  it('labels axes by visible span', () => {
    const t = Date.parse('2026-12-12T20:00:00Z') / 1000
    expect(formatAxisTime(t, 3600)).toBe('21:00')
    expect(formatAxisTime(t, 7 * 86400)).toBe('12.12.')
    expect(formatAxisTime(t, 365 * 86400)).toBe('Dez')
  })
})
