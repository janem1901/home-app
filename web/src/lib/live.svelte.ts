// Data that stays current: loads once, then reloads whenever Supabase Realtime reports
// a change in one of the given tables (CLAUDE.md §4: changes appear on the other device).
// Lists are small, so a reload is simpler and more robust than merging single events.
import type { RealtimeChannel } from '@supabase/supabase-js'
import { clearCache, readCache, writeCache } from './cache'
import { supabase } from './supabase'

export interface LiveQuery<T> {
  readonly data: T | undefined
  readonly loading: boolean
  readonly error: string | null
  /** Loads the data and subscribes to changes; calling it again does nothing. */
  start(): void
  refresh(): Promise<void>
  /** Unsubscribes and forgets the data, e.g. on sign-out. */
  reset(): void
}

const queries: LiveQuery<unknown>[] = []
const RELOAD_DELAY_MS = 150

export interface LiveQueryOptions {
  /** Also reload periodically while the app is visible, for tables without Realtime. */
  pollMs?: number
}

export function liveQuery<T>(
  name: string,
  tables: string[],
  load: () => Promise<T>,
  options: LiveQueryOptions = {},
): LiveQuery<T> {
  const state = $state<{ data: T | undefined; loading: boolean; error: string | null }>({
    data: undefined,
    loading: false,
    error: null,
  })
  let started = false
  let channel: RealtimeChannel | null = null
  let poller: ReturnType<typeof setInterval> | undefined
  let timer: ReturnType<typeof setTimeout> | undefined
  let generation = 0

  const cacheKey = `query:${name}`

  async function refresh(): Promise<void> {
    const current = ++generation
    state.loading = true
    try {
      const data = await load()
      if (current === generation) {
        state.data = data
        state.error = null
        void writeCache(cacheKey, data)
      }
    } catch (error) {
      if (current === generation) {
        state.error = error instanceof Error ? error.message : String(error)
      }
    } finally {
      if (current === generation) {
        state.loading = false
      }
    }
  }

  function scheduleRefresh(): void {
    clearTimeout(timer)
    timer = setTimeout(() => void refresh(), RELOAD_DELAY_MS)
  }

  function start(): void {
    if (started) return
    started = true
    // Show the last stored state at once; the network result replaces it.
    const startGeneration = generation
    void readCache<T>(cacheKey).then((cached) => {
      if (cached !== undefined && state.data === undefined && generation <= startGeneration + 1) {
        state.data = cached
      }
    })
    if (tables.length > 0) {
      channel = supabase.channel(`live:${name}`)
      for (const table of tables) {
        channel.on('postgres_changes', { event: '*', schema: 'public', table }, scheduleRefresh)
      }
      // Also reload after every (re)connect, to catch changes made while disconnected.
      channel.subscribe((status) => {
        if (status === 'SUBSCRIBED') scheduleRefresh()
      })
    }
    if (options.pollMs) {
      poller = setInterval(() => {
        if (document.visibilityState === 'visible') void refresh()
      }, options.pollMs)
    }
    void refresh()
  }

  function reset(): void {
    started = false
    if (channel) {
      void supabase.removeChannel(channel)
      channel = null
    }
    clearInterval(poller)
    clearTimeout(timer)
    generation++
    state.data = undefined
    state.error = null
    state.loading = false
  }

  const query: LiveQuery<T> & { started(): boolean } = {
    get data() {
      return state.data
    },
    get loading() {
      return state.loading
    },
    get error() {
      return state.error
    },
    start,
    refresh,
    reset,
    started: () => started,
  }
  queries.push(query)
  return query
}

export function resetAllQueries(): void {
  for (const query of queries) query.reset()
  void clearCache()
}

// iOS suspends the connection in the background: reload when the app is shown again.
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState !== 'visible') return
  for (const query of queries as (LiveQuery<unknown> & { started(): boolean })[]) {
    if (query.started()) void query.refresh()
  }
})
