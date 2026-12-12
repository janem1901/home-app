import { describe, expect, it } from 'vitest'
import { DEFAULT_ROUTE, hrefFor, parseHash } from './routes'

describe('parseHash', () => {
  it('reads known routes', () => {
    expect(parseHash('#/einkauf')).toBe('einkauf')
    expect(parseHash('#/klima')).toBe('klima')
  })

  it('ignores trailing path segments and query strings', () => {
    expect(parseHash('#/todos/123')).toBe('todos')
    expect(parseHash('#/essen?woche=2026-12-07')).toBe('essen')
  })

  it('falls back to the default route', () => {
    expect(parseHash('')).toBe(DEFAULT_ROUTE)
    expect(parseHash('#/')).toBe(DEFAULT_ROUTE)
    expect(parseHash('#/unbekannt')).toBe(DEFAULT_ROUTE)
  })

  it('round-trips with hrefFor', () => {
    expect(parseHash(hrefFor('einstellungen'))).toBe('einstellungen')
  })
})
