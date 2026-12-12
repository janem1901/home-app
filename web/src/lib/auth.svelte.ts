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

async function loadProfile(userId: string): Promise<void> {
  const { data, error } = await supabase.from('profiles').select('*').eq('id', userId).maybeSingle()
  if (error) {
    // Network problems keep the previous state; the views show their own offline hint.
    return
  }
  auth.profile = data
  auth.profileError = data ? null : 'Diesem Konto ist kein Haushalt zugeordnet.'
}

export async function initAuth(): Promise<void> {
  const { data } = await supabase.auth.getSession()
  auth.session = data.session
  if (data.session) {
    await loadProfile(data.session.user.id)
  }
  auth.ready = true

  supabase.auth.onAuthStateChange((_event, session) => {
    auth.session = session
    if (!session) {
      auth.profile = null
      auth.profileError = null
      // Forget all household data of the previous user.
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
  await supabase.auth.signOut()
}

/** Refreshes the profile, e.g. after the display name changed. */
export async function reloadProfile(): Promise<void> {
  if (auth.session) {
    await loadProfile(auth.session.user.id)
  }
}
