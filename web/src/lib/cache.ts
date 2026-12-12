// Last loaded data per list in IndexedDB, so the app shows something immediately and
// offline (CLAUDE.md §10). Failures are ignored: the cache only speeds things up.
import { clear, createStore, get, set } from 'idb-keyval'

const store = createStore('home-app', 'cache')

export async function readCache<T>(key: string): Promise<T | undefined> {
  try {
    return await get<T>(key, store)
  } catch {
    return undefined
  }
}

export async function writeCache(key: string, value: unknown): Promise<void> {
  try {
    await set(key, value, store)
  } catch {
    // e.g. private mode or storage full
  }
}

export async function clearCache(): Promise<void> {
  try {
    await clear(store)
  } catch {
    // nothing stored
  }
}
