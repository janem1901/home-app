import { liveQuery } from './live.svelte'
import { supabase } from './supabase'
import type { Member, Todo } from './todo-logic'

export const todos = liveQuery('todos', ['todos'], async () => {
  const [items, members] = await Promise.all([
    supabase.from('todos').select('id, title, notes, due_date, assigned_to, is_done, done_at, created_at'),
    supabase.from('profiles').select('id, display_name').order('display_name'),
  ])
  if (items.error) throw items.error
  if (members.error) throw members.error
  return { items: items.data as Todo[], members: members.data as Member[] }
})

export interface TodoInput {
  title: string
  notes: string | null
  due_date: string | null
  assigned_to: string | null
}

async function run(operation: PromiseLike<{ error: { message: string } | null }>): Promise<void> {
  const { error } = await operation
  if (error) throw new Error(error.message)
  await todos.refresh()
}

export function addTodo(input: TodoInput) {
  return run(supabase.from('todos').insert(input))
}

export function updateTodo(id: string, input: TodoInput) {
  return run(supabase.from('todos').update(input).eq('id', id))
}

export function setTodoDone(id: string, isDone: boolean) {
  return run(supabase.from('todos').update({ is_done: isDone }).eq('id', id))
}

export function deleteTodo(id: string) {
  return run(supabase.from('todos').delete().eq('id', id))
}
