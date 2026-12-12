import { liveQuery } from './live.svelte'
import type { Category, Item } from './shopping-logic'
import { supabase } from './supabase'

export const shopping = liveQuery('shopping', ['shopping_items'], async () => {
  const [categories, items] = await Promise.all([
    supabase.from('shopping_categories').select('id, name, sort_order').order('sort_order'),
    supabase.from('shopping_items').select('id, name, quantity, category_id, is_done, created_at'),
  ])
  if (categories.error) throw categories.error
  if (items.error) throw items.error
  return { categories: categories.data as Category[], items: items.data as Item[] }
})

async function run(operation: PromiseLike<{ error: { message: string } | null }>): Promise<void> {
  const { error } = await operation
  if (error) throw new Error(error.message)
  await shopping.refresh()
}

export function addItem(input: { name: string; quantity: string | null; category_id: string }) {
  return run(supabase.from('shopping_items').insert(input))
}

export function updateItem(id: string, patch: { name: string; quantity: string | null; category_id: string }) {
  return run(supabase.from('shopping_items').update(patch).eq('id', id))
}

export function setDone(id: string, isDone: boolean) {
  return run(supabase.from('shopping_items').update({ is_done: isDone }).eq('id', id))
}

export function deleteItem(id: string) {
  return run(supabase.from('shopping_items').delete().eq('id', id))
}

export function removeDone() {
  return run(supabase.from('shopping_items').delete().eq('is_done', true))
}
