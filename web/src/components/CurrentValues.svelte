<script lang="ts">
  import { current } from '../lib/weather.svelte'
  import { formatHumidity, formatPressure, formatReadingTime, formatTemperature, stationState } from '../lib/weather-logic'

  current.start()

  // Re-evaluate the state of the station once a minute even without new data.
  let now = $state(new Date())
  $effect(() => {
    const timer = setInterval(() => (now = new Date()), 60_000)
    return () => clearInterval(timer)
  })

  const station = $derived(current.data?.station ?? null)
  const reading = $derived(current.data?.reading ?? null)
  const status = $derived(reading && stationState(reading.measured_at, station?.sensor_error_at ?? null, now))
</script>

{#if current.data === undefined}
  <p class="muted">{current.error ? `Laden fehlgeschlagen: ${current.error}` : 'Lädt …'}</p>
{:else if station === null}
  <p class="muted">Keine Station eingerichtet.</p>
{:else if reading === null}
  <p class="muted">Noch keine Messwerte von {station.name}.</p>
{:else}
  <div class="values">
    <div>
      <span class="value">{formatTemperature(reading.temperature)}</span>
      <span class="label">Temperatur</span>
    </div>
    <div>
      <span class="value">{formatHumidity(reading.humidity)}</span>
      <span class="label">Feuchtigkeit</span>
    </div>
    <div>
      <span class="value">{formatPressure(reading.pressure)}</span>
      <span class="label">Luftdruck</span>
    </div>
  </div>
  {#if status?.kind === 'sensor'}
    <p class="warning" role="status">Sensor antwortet nicht seit {formatReadingTime(status.since, now)}</p>
  {:else if status?.kind === 'offline'}
    <p class="warning" role="status">Station offline seit {formatReadingTime(status.since, now)}</p>
  {:else}
    <p class="muted stand">{station.name} · Stand {formatReadingTime(reading.measured_at, now)}</p>
  {/if}
{/if}

<style>
  .values {
    display: grid;
    grid-template-columns: repeat(3, 1fr);
    gap: 8px;
  }

  .values div {
    display: grid;
    gap: 2px;
  }

  .value {
    font-size: 22px;
    font-weight: 600;
    font-variant-numeric: tabular-nums;
    white-space: nowrap;
  }

  .label {
    color: var(--muted);
    font-size: 13px;
  }

  p {
    margin: 10px 0 0;
    font-size: 14px;
  }

  .warning {
    padding: 6px 10px;
    border-radius: 8px;
    background: var(--warning-bg);
    color: var(--warning);
    font-weight: 600;
  }
</style>
