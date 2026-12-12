// Pure logic of the to-do list (CLAUDE.md §4), kept apart from Svelte and Supabase.

export interface Todo {
  id: string
  title: string
  notes: string | null
  due_date: string | null
  /** null means both household members. */
  assigned_to: string | null
  is_done: boolean
  done_at: string | null
  created_at: string
}

export interface Member {
  id: string
  display_name: string
}

export type Filter = 'mine' | 'all'

export interface TodoGroups {
  overdue: Todo[]
  today: Todo[]
  later: Todo[]
  noDate: Todo[]
  done: Todo[]
}

/** Mine = assigned to me or to both. */
export function isMine(todo: Todo, me: string): boolean {
  return todo.assigned_to === null || todo.assigned_to === me
}

function byDueThenCreated(a: Todo, b: Todo): number {
  return (a.due_date ?? '').localeCompare(b.due_date ?? '') || a.created_at.localeCompare(b.created_at)
}

/** Sorts into overdue, today, later and without date; done to-dos come last, newest first. */
export function groupTodos(todos: Todo[], today: string, filter: Filter, me: string): TodoGroups {
  const groups: TodoGroups = { overdue: [], today: [], later: [], noDate: [], done: [] }
  for (const todo of todos) {
    if (filter === 'mine' && !isMine(todo, me)) continue
    if (todo.is_done) groups.done.push(todo)
    else if (todo.due_date === null) groups.noDate.push(todo)
    else if (todo.due_date < today) groups.overdue.push(todo)
    else if (todo.due_date === today) groups.today.push(todo)
    else groups.later.push(todo)
  }
  groups.overdue.sort(byDueThenCreated)
  groups.today.sort(byDueThenCreated)
  groups.later.sort(byDueThenCreated)
  groups.noDate.sort((a, b) => a.created_at.localeCompare(b.created_at))
  groups.done.sort((a, b) => (b.done_at ?? '').localeCompare(a.done_at ?? ''))
  return groups
}

/** Open to-dos of the signed-in person that are due today or overdue (for «Heute»). */
export function dueForMe(todos: Todo[], today: string, me: string): Todo[] {
  const groups = groupTodos(todos, today, 'mine', me)
  return [...groups.overdue, ...groups.today]
}

/** "Ich", the other person's name, or "Beide". */
export function assigneeLabel(assignedTo: string | null, me: string, members: Member[]): string {
  if (assignedTo === null) return 'Beide'
  if (assignedTo === me) return 'Ich'
  return members.find((member) => member.id === assignedTo)?.display_name ?? 'Unbekannt'
}
