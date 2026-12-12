import { describe, expect, it } from 'vitest'
import { assigneeLabel, dueForMe, groupTodos, type Member, type Todo } from './todo-logic'

const ANNA = 'anna'
const BEN = 'ben'
const TODAY = '2026-12-12'

function todo(title: string, due_date: string | null, assigned_to: string | null = null, extra: Partial<Todo> = {}): Todo {
  return {
    id: title,
    title,
    notes: null,
    due_date,
    assigned_to,
    is_done: false,
    done_at: null,
    created_at: `2026-12-01T00:00:00Z`,
    ...extra,
  }
}

const todos: Todo[] = [
  todo('Steuern', '2026-12-22', BEN),
  todo('Velo', '2026-12-10', ANNA),
  todo('Altpapier', TODAY, null),
  todo('Fotos', null, null),
  todo('Arzt', '2026-12-05', BEN),
  todo('Fenster', '2026-12-15', ANNA),
  todo('Erledigt alt', '2026-12-01', null, { is_done: true, done_at: '2026-12-02T10:00:00Z' }),
  todo('Erledigt neu', '2026-12-01', null, { is_done: true, done_at: '2026-12-11T10:00:00Z' }),
]

describe('groupTodos', () => {
  it('sorts all to-dos into overdue, today, later and without date', () => {
    const groups = groupTodos(todos, TODAY, 'all', ANNA)
    expect(groups.overdue.map((t) => t.title)).toEqual(['Arzt', 'Velo'])
    expect(groups.today.map((t) => t.title)).toEqual(['Altpapier'])
    expect(groups.later.map((t) => t.title)).toEqual(['Fenster', 'Steuern'])
    expect(groups.noDate.map((t) => t.title)).toEqual(['Fotos'])
    expect(groups.done.map((t) => t.title)).toEqual(['Erledigt neu', 'Erledigt alt'])
  })

  it('«Meine» keeps to-dos for me and for both', () => {
    const groups = groupTodos(todos, TODAY, 'mine', ANNA)
    expect(groups.overdue.map((t) => t.title)).toEqual(['Velo'])
    expect(groups.later.map((t) => t.title)).toEqual(['Fenster'])
    expect(groups.today.map((t) => t.title)).toEqual(['Altpapier'])
  })
})

describe('dueForMe', () => {
  it('lists my overdue and today to-dos, including those for both', () => {
    expect(dueForMe(todos, TODAY, ANNA).map((t) => t.title)).toEqual(['Velo', 'Altpapier'])
  })
})

describe('assigneeLabel', () => {
  const members: Member[] = [
    { id: ANNA, display_name: 'Anna' },
    { id: BEN, display_name: 'Ben' },
  ]

  it('names the assignee from my point of view', () => {
    expect(assigneeLabel(null, ANNA, members)).toBe('Beide')
    expect(assigneeLabel(ANNA, ANNA, members)).toBe('Ich')
    expect(assigneeLabel(BEN, ANNA, members)).toBe('Ben')
  })
})
