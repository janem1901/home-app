import { hrefFor, parseHash, type RouteName } from './routes'

/** Current route, kept in sync with the location hash. */
export const router = $state({ route: parseHash(location.hash) })

/** Reads the hash; unknown or empty hashes are replaced, so the address always shows the route. */
function syncFromHash(): void {
  router.route = parseHash(location.hash)
  if (location.hash !== hrefFor(router.route)) {
    history.replaceState(null, '', hrefFor(router.route))
  }
}

syncFromHash()
window.addEventListener('hashchange', syncFromHash)

export function navigate(route: RouteName, { replace = false } = {}): void {
  if (replace) {
    history.replaceState(null, '', hrefFor(route))
    router.route = route
  } else {
    location.hash = hrefFor(route)
  }
}
