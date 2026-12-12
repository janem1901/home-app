<script lang="ts">
  import uPlot from 'uplot'
  import 'uplot/dist/uPlot.min.css'
  import { formatAxisTime, formatPointTime, type Series } from '../lib/weather-logic'

  let {
    title,
    t,
    values,
    format,
    resolution,
    colorVar,
  }: {
    title: string
    t: number[]
    values: (number | null)[]
    format: (value: number) => string
    resolution: Series['resolution']
    colorVar: string
  } = $props()

  let target: HTMLDivElement
  let width = $state(0)
  let hoverIndex = $state<number | null>(null)
  let scheme = $state(0)

  const axisNumber = new Intl.NumberFormat('de-CH', { maximumFractionDigits: 1 })

  const present = $derived(values.filter((value): value is number => value !== null))
  const summary = $derived(
    present.length === 0 ? 'Keine Daten' : `min ${format(Math.min(...present))} · max ${format(Math.max(...present))}`,
  )
  const readout = $derived.by(() => {
    if (hoverIndex === null) return summary
    const value = values[hoverIndex]
    return value === null || value === undefined
      ? 'Keine Daten'
      : `${format(value)} · ${formatPointTime(t[hoverIndex], resolution)}`
  })

  // Colours come from the design tokens; rebuild the chart when light/dark mode changes.
  $effect(() => {
    const media = matchMedia('(prefers-color-scheme: dark)')
    const onChange = () => scheme++
    media.addEventListener('change', onChange)
    return () => media.removeEventListener('change', onChange)
  })

  $effect(() => {
    void scheme
    if (width === 0 || t.length === 0) return
    const styles = getComputedStyle(document.documentElement)
    const color = styles.getPropertyValue(colorVar).trim()
    const muted = styles.getPropertyValue('--muted').trim()
    const grid = styles.getPropertyValue('--border').trim()
    const span = t[t.length - 1] - t[0]
    const font = '11px -apple-system, BlinkMacSystemFont, "Segoe UI", system-ui, sans-serif'

    const plot = new uPlot(
      {
        width,
        height: 160,
        padding: [6, 6, 0, 0],
        legend: { show: false },
        cursor: { drag: { x: false, y: false }, points: { size: 7 } },
        scales: { x: { time: true } },
        series: [
          {},
          {
            stroke: color,
            width: 2,
            fill: /^#[0-9a-f]{6}$/i.test(color) ? `${color}22` : undefined,
            points: { show: false },
            spanGaps: false,
          },
        ],
        axes: [
          {
            stroke: muted,
            font,
            space: 64,
            grid: { stroke: grid, width: 1 },
            ticks: { stroke: grid, width: 1, size: 4 },
            values: (_u, splits) => splits.map((split) => formatAxisTime(split, span)),
          },
          {
            stroke: muted,
            font,
            size: 42,
            grid: { stroke: grid, width: 1 },
            ticks: { show: false },
            values: (_u, splits) => splits.map((split) => axisNumber.format(split)),
          },
        ],
        hooks: {
          setCursor: [(u) => (hoverIndex = u.cursor.idx ?? null)],
        },
      },
      [t, values],
      target,
    )
    return () => plot.destroy()
  })
</script>

<figure class="card">
  <figcaption>
    <span class="title">{title}</span>
    <span class="readout">{readout}</span>
  </figcaption>
  <div class="plot" bind:clientWidth={width}>
    <div bind:this={target}></div>
  </div>
</figure>

<style>
  figure {
    margin: 0 0 12px;
    padding: 12px 12px 6px;
  }

  figcaption {
    display: flex;
    justify-content: space-between;
    gap: 8px;
    margin: 0 4px 6px;
  }

  .title {
    font-weight: 600;
  }

  .readout {
    color: var(--muted);
    font-size: 14px;
    font-variant-numeric: tabular-nums;
    text-align: right;
  }

  .plot {
    min-height: 160px;
  }
</style>
