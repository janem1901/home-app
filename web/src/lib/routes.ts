// Hash routes of the app (CLAUDE.md E5). GitHub Pages has no server-side routing.

export const ROUTES = ['heute', 'einkauf', 'todos', 'essen', 'klima', 'einstellungen', 'login'] as const

export type RouteName = (typeof ROUTES)[number]

export const DEFAULT_ROUTE: RouteName = 'heute'

export const TITLES: Record<RouteName, string> = {
  heute: 'Heute',
  einkauf: 'Einkauf',
  todos: 'To-dos',
  essen: 'Essensplan',
  klima: 'Klima',
  einstellungen: 'Einstellungen',
  login: 'Anmelden',
}

/** Returns the route for a location hash such as "#/einkauf"; unknown hashes fall back to the default. */
export function parseHash(hash: string): RouteName {
  const name = hash.replace(/^#\/?/, '').split(/[/?]/)[0]
  return (ROUTES as readonly string[]).includes(name) ? (name as RouteName) : DEFAULT_ROUTE
}

export function hrefFor(route: RouteName): string {
  return `#/${route}`
}
