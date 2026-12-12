<script lang="ts">
  import { addDays, formatDayShort, formatWeekRange, mondayOf, todayIso, weekDays } from '../lib/dates'
  import { meals, mealWeek, setDish, showWeek } from '../lib/meals.svelte'
  import { network } from '../lib/network.svelte'

  meals.start()

  let today = $state(todayIso())
  $effect(() => {
    const update = () => (today = todayIso())
    document.addEventListener('visibilitychange', update)
    return () => document.removeEventListener('visibilitychange', update)
  })

  const days = $derived(weekDays(mealWeek.monday))
  const dishes = $derived(new Map((meals.data?.meals ?? []).map((meal) => [meal.date, meal.dish])))
  const isCurrentWeek = $derived(mealWeek.monday === mondayOf(today))

  let editingDate = $state<string | null>(null)
  let draft = $state('')
  let busy = $state(false)
  let actionError = $state<string | null>(null)

  function startEdit(date: string) {
    editingDate = date
    draft = dishes.get(date) ?? ''
  }

  async function save(event: SubmitEvent) {
    event.preventDefault()
    if (!editingDate) return
    busy = true
    actionError = null
    try {
      await setDish(editingDate, draft)
      editingDate = null
    } catch (error) {
      actionError = error instanceof Error ? error.message : String(error)
    } finally {
      busy = false
    }
  }

  function focus(node: HTMLInputElement) {
    node.focus()
  }
</script>

<fieldset class="editable" disabled={!network.online}>
<div class="week">
  <button class="nav" type="button" aria-label="Vorherige Woche" onclick={() => showWeek(addDays(mealWeek.monday, -7))}>‹</button>
  <div class="range">
    <strong>{formatWeekRange(mealWeek.monday)}</strong>
    {#if !isCurrentWeek}
      <button class="link" type="button" onclick={() => showWeek(mondayOf(today))}>Diese Woche</button>
    {/if}
  </div>
  <button class="nav" type="button" aria-label="Nächste Woche" onclick={() => showWeek(addDays(mealWeek.monday, 7))}>›</button>
</div>

{#if actionError}
  <p class="error" role="alert">{actionError}</p>
{/if}

<ul class="card">
  {#each days as date (date)}
    <li class:today={date === today}>
      <span class="day">{formatDayShort(date)}</span>
      {#if editingDate === date}
        <form onsubmit={save}>
          <input class="input" aria-label="Gericht am {formatDayShort(date)}" placeholder="Gericht" bind:value={draft} use:focus />
          <div class="actions">
            <button class="button" type="submit" disabled={busy}>Speichern</button>
            <button class="button secondary" type="button" onclick={() => (editingDate = null)}>Abbrechen</button>
          </div>
        </form>
      {:else}
        <button class="dish" type="button" onclick={() => startEdit(date)}>
          {#if dishes.get(date)}
            {dishes.get(date)}
          {:else}
            <span class="muted">{meals.data === undefined ? '…' : 'Noch nichts geplant'}</span>
          {/if}
        </button>
      {/if}
    </li>
  {/each}
</ul>

{#if meals.error && meals.data === undefined}
  <p class="error">Laden fehlgeschlagen: {meals.error}</p>
{/if}
</fieldset>

<style>
  .week {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    margin-bottom: 12px;
  }

  .range {
    display: grid;
    justify-items: center;
    text-align: center;
  }

  .nav {
    width: 44px;
    height: 44px;
    border: 0;
    border-radius: var(--radius);
    background: var(--surface-2);
    font-size: 26px;
    line-height: 1;
  }

  .link {
    padding: 2px 0;
    border: 0;
    background: none;
    color: var(--accent);
    font-size: 15px;
  }

  .error {
    color: var(--danger);
  }

  ul {
    margin: 0;
    padding: 0 16px;
    list-style: none;
  }

  li {
    display: grid;
    grid-template-columns: 84px 1fr;
    align-items: center;
    min-height: 52px;
  }

  li + li {
    border-top: 1px solid var(--border);
  }

  .day {
    color: var(--muted);
    font-size: 15px;
  }

  li.today .day {
    color: var(--accent);
    font-weight: 700;
  }

  .dish {
    min-height: 52px;
    padding: 0;
    border: 0;
    background: none;
    text-align: left;
  }

  form {
    display: grid;
    gap: 8px;
    padding: 10px 0;
  }

  .actions {
    display: flex;
    gap: 8px;
  }

  .actions .button {
    flex: 1;
  }
</style>
