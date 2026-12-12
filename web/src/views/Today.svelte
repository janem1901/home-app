<script lang="ts">
  import CurrentValues from '../components/CurrentValues.svelte'
  import { auth } from '../lib/auth.svelte'
  import { formatRelativeDay, todayIso } from '../lib/dates'
  import { meals } from '../lib/meals.svelte'
  import { hrefFor } from '../lib/routes'
  import { openCount } from '../lib/shopping-logic'
  import { shopping } from '../lib/shopping.svelte'
  import { dueForMe } from '../lib/todo-logic'
  import { todos } from '../lib/todos.svelte'

  shopping.start()
  todos.start()
  meals.start()

  let today = $state(todayIso())
  $effect(() => {
    const update = () => (today = todayIso())
    document.addEventListener('visibilitychange', update)
    return () => document.removeEventListener('visibilitychange', update)
  })

  const me = $derived(auth.profile?.id ?? '')
  const dish = $derived(meals.data?.meals.find((meal) => meal.date === today)?.dish ?? null)
  const due = $derived(dueForMe(todos.data?.items ?? [], today, me))
  const openItems = $derived(openCount(shopping.data?.items ?? []))
</script>

<a class="card block" href={hrefFor('klima')}>
  <CurrentValues />
</a>

<section>
  <h2>Essen heute</h2>
  <a class="card block" href={hrefFor('essen')}>
    {#if meals.data === undefined}
      <span class="muted">…</span>
    {:else if dish}
      {dish}
    {:else}
      <span class="muted">Noch nichts geplant</span>
    {/if}
  </a>
</section>

<section>
  <h2>Fällige To-dos</h2>
  <a class="card block" href={hrefFor('todos')}>
    {#if todos.data === undefined}
      <span class="muted">…</span>
    {:else if due.length === 0}
      <span class="muted">Nichts fällig</span>
    {:else}
      <ul>
        {#each due as todo (todo.id)}
          <li>
            <span>{todo.title}</span>
            {#if todo.due_date}
              <span class="due" class:overdue={todo.due_date < today}>{formatRelativeDay(todo.due_date, today)}</span>
            {/if}
          </li>
        {/each}
      </ul>
    {/if}
  </a>
</section>

<section>
  <h2>Einkauf</h2>
  <a class="card block" href={hrefFor('einkauf')}>
    {#if shopping.data === undefined}
      <span class="muted">…</span>
    {:else if openItems === 0}
      <span class="muted">Nichts auf der Liste</span>
    {:else}
      {openItems === 1 ? '1 Artikel offen' : `${openItems} Artikel offen`}
    {/if}
  </a>
</section>

<style>
  .block {
    display: block;
    color: inherit;
    text-decoration: none;
  }

  section {
    margin-top: 16px;
  }

  h2 {
    margin: 0 0 6px 4px;
    color: var(--muted);
    font-size: 13px;
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
  }

  ul {
    display: grid;
    gap: 6px;
    margin: 0;
    padding: 0;
    list-style: none;
  }

  li {
    display: flex;
    justify-content: space-between;
    gap: 12px;
  }

  .due {
    color: var(--muted);
    font-size: 15px;
    white-space: nowrap;
  }

  .overdue {
    color: var(--danger);
    font-weight: 600;
  }
</style>
