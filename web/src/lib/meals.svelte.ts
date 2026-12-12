import { addDays, mondayOf, todayIso } from './dates'
import { liveQuery } from './live.svelte'
import { supabase } from './supabase'

export interface Meal {
  date: string
  dish: string
}

/** Monday of the week shown in the meal plan. */
export const mealWeek = $state({ monday: mondayOf(todayIso()) })

export const meals = liveQuery('meals', ['meal_plan'], async () => {
  const monday = mealWeek.monday
  const today = todayIso()
  // Load the shown week and today (for «Heute»), whichever week is shown.
  const from = monday < today ? monday : today
  const to = addDays(monday, 6) > today ? addDays(monday, 6) : today
  const { data, error } = await supabase
    .from('meal_plan')
    .select('date, dish')
    .gte('date', from)
    .lte('date', to)
  if (error) throw error
  return { monday, meals: data as Meal[] }
})

export function showWeek(monday: string): void {
  mealWeek.monday = monday
  void meals.refresh()
}

async function run(operation: PromiseLike<{ error: { message: string } | null }>): Promise<void> {
  const { error } = await operation
  if (error) throw new Error(error.message)
  await meals.refresh()
}

/** Sets the dish of a day; an empty dish removes the entry. */
export function setDish(date: string, dish: string) {
  const trimmed = dish.trim()
  if (trimmed === '') {
    return run(supabase.from('meal_plan').delete().eq('date', date))
  }
  // household_id is filled in by the database (CLAUDE.md §6).
  return run(
    supabase
      .from('meal_plan')
      .upsert({ date, dish: trimmed } as { date: string; dish: string; household_id: string }, {
        onConflict: 'household_id,date',
      }),
  )
}
