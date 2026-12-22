import { liveQuery } from './live.svelte'
import { supabase } from './supabase'
import type { Range, Series } from './weather-logic'

export interface Reading {
  measured_at: string
  temperature: number
  humidity: number
  pressure: number
}

export interface Station {
  id: string
  name: string
  /** Last report that the sensor does not answer; missing in data cached by older versions. */
  sensor_error_at?: string | null
}

/**
 * Station and its latest reading. Measurements are not in the Realtime publication,
 * so this polls every minute while the app is visible (the Pi uploads every 5 minutes).
 */
export const current = liveQuery(
  'weather-current',
  [],
  async () => {
    const station = await supabase
      .from('stations')
      .select('id, name, sensor_error_at')
      .order('name')
      .limit(1)
      .maybeSingle()
    if (station.error) throw station.error
    if (!station.data) return { station: null, reading: null }
    const reading = await supabase
      .from('measurements')
      .select('measured_at, temperature, humidity, pressure')
      .eq('station_id', station.data.id)
      .order('measured_at', { ascending: false })
      .limit(1)
      .maybeSingle()
    if (reading.error) throw reading.error
    return { station: station.data as Station, reading: reading.data as Reading | null }
  },
  { pollMs: 60_000 },
)

/** Time series for the charts; the database picks the resolution (CLAUDE.md §7). */
export async function loadSeries(stationId: string, range: Range): Promise<Series> {
  const { data, error } = await supabase.rpc('get_weather_series', { station_id: stationId, range })
  if (error) throw error
  return data as unknown as Series
}
