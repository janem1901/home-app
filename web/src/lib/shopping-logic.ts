// Pure logic of the shopping list, kept apart from Svelte and Supabase for testing.

export interface Category {
  id: string
  name: string
  sort_order: number
}

export interface Item {
  id: string
  name: string
  quantity: string | null
  category_id: string
  is_done: boolean
  created_at: string
}

export interface Group {
  category: Category
  items: Item[]
}

export const DEFAULT_CATEGORY = 'Diverses'

/**
 * Groups items by category in store order (sort_order). Within a category items keep
 * the order in which they were added, so ticking one off does not move the list.
 */
export function groupItems(categories: Category[], items: Item[]): Group[] {
  const byCategory = new Map<string, Item[]>()
  for (const item of [...items].sort((a, b) => a.created_at.localeCompare(b.created_at))) {
    const list = byCategory.get(item.category_id) ?? []
    list.push(item)
    byCategory.set(item.category_id, list)
  }
  return [...categories]
    .sort((a, b) => a.sort_order - b.sort_order)
    .filter((category) => byCategory.has(category.id))
    .map((category) => ({ category, items: byCategory.get(category.id)! }))
}

export function openCount(items: Item[]): number {
  return items.filter((item) => !item.is_done).length
}

export function doneCount(items: Item[]): number {
  return items.filter((item) => item.is_done).length
}

export function defaultCategoryId(categories: Category[]): string | undefined {
  return categories.find((category) => category.name === DEFAULT_CATEGORY)?.id ?? categories.at(-1)?.id
}

/** Trims input; empty quantities become null. */
export function cleanInput(name: string, quantity: string): { name: string; quantity: string | null } {
  const trimmedQuantity = quantity.trim()
  return { name: name.trim(), quantity: trimmedQuantity === '' ? null : trimmedQuantity }
}
