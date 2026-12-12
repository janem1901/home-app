import { liveQuery } from './live.svelte'
import { supabase } from './supabase'

/** The own ntfy topic; RLS returns only the row of the signed-in person (CLAUDE.md §6). */
export const notificationSettings = liveQuery('notification-settings', [], async () => {
  const { data, error } = await supabase.from('notification_settings').select('ntfy_topic').maybeSingle()
  if (error) throw error
  return { topic: data?.ntfy_topic ?? null }
})

async function run(operation: PromiseLike<{ error: { message: string } | null }>): Promise<void> {
  const { error } = await operation
  if (error) throw new Error(error.message)
  await notificationSettings.refresh()
}

export function saveTopic(topic: string) {
  // user_id is filled in by the database.
  return run(
    supabase
      .from('notification_settings')
      .upsert({ ntfy_topic: topic }, { onConflict: 'user_id' }),
  )
}

export function removeTopic() {
  return run(supabase.from('notification_settings').delete().not('user_id', 'is', null))
}
