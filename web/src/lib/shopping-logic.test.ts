import { describe, expect, it } from 'vitest'
import { cleanInput, defaultCategoryId, doneCount, groupItems, openCount, type Category, type Item } from './shopping-logic'

const categories: Category[] = [
  { id: 'misc', name: 'Diverses', sort_order: 100 },
  { id: 'fruit', name: 'Früchte & Gemüse', sort_order: 10 },
  { id: 'dairy', name: 'Milchprodukte & Eier', sort_order: 30 },
]

function item(id: string, category_id: string, created_at: string, is_done = false): Item {
  return { id, name: id, quantity: null, category_id, is_done, created_at }
}

describe('groupItems', () => {
  it('orders groups by store order and skips empty categories', () => {
    const groups = groupItems(categories, [
      item('Batterien', 'misc', '2026-12-12T10:00:00Z'),
      item('Äpfel', 'fruit', '2026-12-12T10:01:00Z'),
    ])
    expect(groups.map((g) => g.category.name)).toEqual(['Früchte & Gemüse', 'Diverses'])
  })

  it('keeps items in the order they were added, also when done', () => {
    const groups = groupItems(categories, [
      item('Joghurt', 'dairy', '2026-12-12T10:02:00Z'),
      item('Milch', 'dairy', '2026-12-12T10:00:00Z', true),
      item('Butter', 'dairy', '2026-12-12T10:01:00Z'),
    ])
    expect(groups[0].items.map((i) => i.name)).toEqual(['Milch', 'Butter', 'Joghurt'])
  })
})

describe('counts and defaults', () => {
  const items = [item('a', 'misc', '1', true), item('b', 'misc', '2'), item('c', 'fruit', '3')]

  it('counts open and done items', () => {
    expect(openCount(items)).toBe(2)
    expect(doneCount(items)).toBe(1)
  })

  it('uses «Diverses» as default category', () => {
    expect(defaultCategoryId(categories)).toBe('misc')
  })

  it('cleans input', () => {
    expect(cleanInput('  Brot ', '  ')).toEqual({ name: 'Brot', quantity: null })
    expect(cleanInput('Milch', ' 2 l ')).toEqual({ name: 'Milch', quantity: '2 l' })
  })
})
