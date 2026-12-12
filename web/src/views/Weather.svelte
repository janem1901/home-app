<!-- «Klima» in the UI (CLAUDE.md §4): the sensor stands indoors. -->
<script lang="ts">
  import Chart from '../components/Chart.svelte'
  import CurrentValues from '../components/CurrentValues.svelte'
  import { current, loadSeries } from '../lib/weather.svelte'
  import {
    formatHumidity,
    formatPressure,
    formatTemperature,
    RANGES,
    withGaps,
    type ChartData,
    type Range,
    type Series,
  } from '../lib/weather-logic'

  const RANGE_KEY = 'home-app:climate-range'
  const REFRESH_MS = 5 * 60_000

  function readRange(): Range {
    try {
      const stored = localStorage.getItem(RANGE_KEY)
      return RANGES.some((range) => range.value === stored) ? (stored as Range) : '24h'
    } catch {
      return '24h'
    }
  }

  let range = $state<Range>(readRange())
  let data = $state<ChartData | null>(null)
  let resolution = $state<Series['resolution']>('raw')
  let loading = $state(false)
  let error = $state<string | null>(null)
  let tick = $state(0)

  const stationId = $derived(current.data?.station?.id ?? null)

  function select(value: Range) {
    range = value
    try {
      localStorage.setItem(RANGE_KEY, value)
    } catch {
      // Storage unavailable: the range just is not remembered.
    }
  }

  // Reload the series every 5 minutes and when the app comes back to the foreground.
  $effect(() => {
    const timer = setInterval(() => {
      if (document.visibilityState === 'visible') tick++
    }, REFRESH_MS)
    const onVisible = () => {
      if (document.visibilityState === 'visible') tick++
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => {
      clearInterval(timer)
      document.removeEventListener('visibilitychange', onVisible)
    }
  })

  $effect(() => {
    void tick
    const id = stationId
    const selected = range
    if (id === null) return
    let cancelled = false
    loading = true
    loadSeries(id, selected)
      .then((series) => {
        if (cancelled) return
        data = withGaps(series)
        resolution = series.resolution
        error = null
      })
      .catch((failure) => {
        if (!cancelled) error = failure instanceof Error ? failure.message : String(failure)
      })
      .finally(() => {
        if (!cancelled) loading = false
      })
    return () => {
      cancelled = true
    }
  })
</script>

<div class="card current">
  <CurrentValues />
</div>

<div class="ranges" role="group" aria-label="Zeitraum">
  {#each RANGES as option (option.value)}
    <button type="button" aria-pressed={range === option.value} onclick={() => select(option.value)}>
      {option.label}
    </button>
  {/each}
</div>

{#if error}
  <p class="error" role="alert">Laden fehlgeschlagen: {error}</p>
{/if}

{#if data === null}
  {#if stationId !== null}<p class="muted">{loading ? 'Lädt …' : ''}</p>{/if}
{:else if data.t.length === 0}
  <p class="muted">Keine Messwerte in diesem Zeitraum.</p>
{:else}
  <div class:stale={loading}>
    <Chart title="Temperatur" t={data.t} values={data.temperature} format={formatTemperature} {resolution} colorVar="--chart-temperature" />
    <Chart title="Luftfeuchtigkeit" t={data.t} values={data.humidity} format={formatHumidity} {resolution} colorVar="--chart-humidity" />
    <Chart title="Luftdruck" t={data.t} values={data.pressure} format={formatPressure} {resolution} colorVar="--chart-pressure" />
  </div>
{/if}

<style>
  .current {
    margin-bottom: 12px;
  }

  .ranges {
    display: grid;
    grid-template-columns: repeat(5, 1fr);
    gap: 2px;
    margin-bottom: 12px;
    padding: 2px;
    border-radius: 10px;
    background: var(--surface-2);
  }

  .ranges button {
    min-height: 34px;
    border: 0;
    border-radius: 8px;
    background: none;
    color: var(--muted);
    font-size: 15px;
  }

  .ranges button[aria-pressed='true'] {
    background: var(--surface);
    color: var(--text);
    font-weight: 600;
    box-shadow: 0 1px 2px rgb(0 0 0 / 0.12);
  }

  .error {
    color: var(--danger);
  }

  .stale {
    opacity: 0.6;
    transition: opacity 0.2s;
  }
</style>
