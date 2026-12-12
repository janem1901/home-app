import type { Session } from '@supabase/supabase-js'
import type { Tables } from './database.types'
import { resetAllQueries } from './live.svelte'
import { supabase } from './supabase'

export type Profile = Tables<'profiles'>

interface AuthState {
  /** False until the stored session has been read. */
  ready: boolean
  session: Session | null
  profile: Profile | null
  /** Set when a signed-in user has no profile, e.g. the technical station user. */
  profileError: string | null
}

export const auth = $state<AuthState>({ ready: false, session: null, profile: null, profileError: null })

// The profile is kept locally, so the app starts without waiting for the network (§10).
const PROFILE_KEY = 'home-app:profile'

function readCachedProfile(userId: string): Profile | null {
  try {
    const profile = JSON.parse(localStorage.getItem(PROFILE_KEY) ?? 'null') as Profile | null
    return profile?.id === userId ? profile : null
  } catch {
    return null
  }
}

function writeCachedProfile(profile: Profile | null): void {
  try {
    if (profile) localStorage.setItem(PROFILE_KEY, JSON.stringify(profile))
    else localStorage.removeItem(PROFILE_KEY)
  } catch {
    // Storage unavailable: the profile is loaded from the network each time.
  }
}

async function loadProfile(userId: string): Promise<void> {
  const { data, error } = await supabase.from('profiles').select('*').eq('id', userId).maybeSingle()
  if (error) {
    // Network problems keep the previous state; the app shows its offline hint.
    return
  }
  auth.profile = data
  auth.profileError = data ? null : 'Diesem Konto ist kein Haushalt zugeordnet.'
  writeCachedProfile(data)
}

export async function initAuth(): Promise<void> {
  const { data } = await supabase.auth.getSession()
  auth.session = data.session
  if (data.session) {
    const cached = readCachedProfile(data.session.user.id)
    if (cached) {
      auth.profile = cached
      void loadProfile(data.session.user.id)
    } else {
      await loadProfile(data.session.user.id)
    }
  }
  auth.ready = true

  supabase.auth.onAuthStateChange((_event, session) => {
    auth.session = session
    if (!session) {
      auth.profile = null
      auth.profileError = null
      writeCachedProfile(null)
      // Forget all household data of the previous user, also the stored lists.
      resetAllQueries()
    } else if (auth.profile?.id !== session.user.id) {
      // Supabase advises against awaiting its calls inside this callback.
      setTimeout(() => void loadProfile(session.user.id), 0)
    }
  })
}

/** Sends a one-time code; never creates new accounts (registration is closed, CLAUDE.md §6). */
export async function requestCode(email: string) {
  return supabase.auth.signInWithOtp({ email, options: { shouldCreateUser: false } })
}

export async function verifyCode(email: string, token: string) {
  return supabase.auth.verifyOtp({ email, token, type: 'email' })
}

export async function signOut(): Promise<void> {
  const { error } = await supabase.auth.signOut()
  if (error) {
    // Offline the session cannot be revoked on the server; at least end it here.
    await supabase.auth.signOut({ scope: 'local' })
  }
}

/** Changes the display name of the signed-in person (CLAUDE.md §4, Einstellungen). */
export async function updateDisplayName(name: string): Promise<void> {
  if (!auth.session) return
  const { error } = await supabase.from('profiles').update({ display_name: name }).eq('id', auth.session.user.id)
  if (error) throw new Error(error.message)
  await loadProfile(auth.session.user.id)
}

/** Refreshes the profile, e.g. after the display name changed. */
export async function reloadProfile(): Promise<void> {
  if (auth.session) {
    await loadProfile(auth.session.user.id)
  }
}
