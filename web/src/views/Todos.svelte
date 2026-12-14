<script lang="ts">
  import Icon from '../components/Icon.svelte'
  import TodoFields from '../components/TodoFields.svelte'
  import { auth } from '../lib/auth.svelte'
  import { network } from '../lib/network.svelte'
  import { formatRelativeDay, todayIso } from '../lib/dates'
  import { assigneeLabel, groupTodos, type Filter, type Todo } from '../lib/todo-logic'
  import { addTodo, deleteTodo, setTodoDone, todos, updateTodo, type TodoInput } from '../lib/todos.svelte'

  todos.start()

  const FILTER_KEY = 'home-app:todo-filter'
  function readFilter(): Filter {
    try {
      return localStorage.getItem(FILTER_KEY) === 'all' ? 'all' : 'mine'
    } catch {
      return 'mine'
    }
  }

  let filter = $state<Filter>(readFilter())
  let today = $state(todayIso())

  $effect(() => {
    try {
      localStorage.setItem(FILTER_KEY, filter)
    } catch {
      // Storage unavailable: the filter just is not remembered.
    }
  })

  $effect(() => {
    const update = () => (today = todayIso())
    document.addEventListener('visibilitychange', update)
    return () => document.removeEventListener('visibilitychange', update)
  })

  const me = $derived(auth.profile?.id ?? '')
  const members = $derived(todos.data?.members ?? [])
  const groups = $derived(groupTodos(todos.data?.items ?? [], today, filter, me))
  const openCount = $derived(groups.overdue.length + groups.today.length + groups.later.length + groups.noDate.length)
  const sections = $derived([
    { key: 'overdue', title: 'Überfällig', items: groups.overdue },
    { key: 'today', title: 'Heute', items: groups.today },
    { key: 'later', title: 'Später', items: groups.later },
    { key: 'noDate', title: 'Ohne Datum', items: groups.noDate },
  ])

  // New to-do
  let title = $state('')
  let showDetails = $state(false)
  let dueDate = $state('')
  let assignee = $state('')
  let notes = $state('')

  // To-do shown in full (one at a time) and to-do being edited
  let expandedId = $state<string | null>(null)
  let editingId = $state<string | null>(null)
  let editTitle = $state('')
  let editDue = $state('')
  let editAssignee = $state('')
  let editNotes = $state('')

  let busy = $state(false)
  let actionError = $state<string | null>(null)

  function toInput(rawTitle: string, rawDue: string, rawAssignee: string, rawNotes: string): TodoInput {
    const trimmedNotes = rawNotes.trim()
    return {
      title: rawTitle.trim(),
      notes: trimmedNotes === '' ? null : trimmedNotes,
      due_date: rawDue === '' ? null : rawDue,
      assigned_to: rawAssignee === '' ? null : rawAssignee,
    }
  }

  async function perform(action: () => Promise<void>): Promise<boolean> {
    busy = true
    actionError = null
    try {
      await action()
      return true
    } catch (error) {
      actionError = error instanceof Error ? error.message : String(error)
      return false
    } finally {
      busy = false
    }
  }

  function resetNew() {
    title = ''
    dueDate = ''
    assignee = ''
    notes = ''
    showDetails = false
  }

  async function add(event: SubmitEvent) {
    event.preventDefault()
    const input = toInput(title, dueDate, assignee, notes)
    if (!input.title) return
    if (await perform(() => addTodo(input))) resetNew()
  }

  function toggle(id: string) {
    expandedId = expandedId === id ? null : id
  }

  // Leaves the to-do expanded, so saving or cancelling returns to the full view.
  function startEdit(todo: Todo) {
    editingId = todo.id
    editTitle = todo.title
    editDue = todo.due_date ?? ''
    editAssignee = todo.assigned_to ?? ''
    editNotes = todo.notes ?? ''
  }

  async function saveEdit(event: SubmitEvent) {
    event.preventDefault()
    const input = toInput(editTitle, editDue, editAssignee, editNotes)
    if (!editingId || !input.title) return
    const id = editingId
    if (await perform(() => updateTodo(id, input))) editingId = null
  }

  async function remove(id: string) {
    if (await perform(() => deleteTodo(id))) editingId = null
  }
</script>

<div class="filter" role="group" aria-label="Filter">
  <button type="button" aria-pressed={filter === 'mine'} onclick={() => (filter = 'mine')}>Meine</button>
  <button type="button" aria-pressed={filter === 'all'} onclick={() => (filter = 'all')}>Alle</button>
</div>

<fieldset class="editable" disabled={!network.online}>
<form class="add card" onsubmit={add}>
  <div class="row">
    <label class="visually-hidden" for="todo-title">Neues To-do</label>
    <input id="todo-title" class="input" placeholder="Neues To-do" autocomplete="off" bind:value={title} />
    {#if !showDetails}
      <button class="button icon-button" type="submit" disabled={busy || !title.trim()} aria-label="Speichern">
        <Icon name="plus" />
      </button>
    {/if}
  </div>
  {#if showDetails}
    <TodoFields bind:dueDate bind:assignee bind:notes {members} {me} idPrefix="new" />
    <div class="row actions">
      <button class="button" type="submit" disabled={busy || !title.trim()}>Speichern</button>
      <button class="button secondary" type="button" onclick={resetNew}>Abbrechen</button>
    </div>
  {:else}
    <button class="link" type="button" onclick={() => (showDetails = true)}>Fälligkeit, Zuweisung, Notiz</button>
  {/if}
</form>

{#if actionError}
  <p class="error" role="alert">{actionError}</p>
{/if}
</fieldset>

<!-- Outside the offline fieldset: reading (expanding) also works offline; the
     controls that change data are disabled one by one. -->
{#snippet todoItem(todo: Todo, overdue: boolean)}
  {@const expanded = expandedId === todo.id}
  <li class:done={todo.is_done}>
    {#if editingId === todo.id}
      <fieldset class="editable edit-wrap" disabled={!network.online}>
        <form class="edit" onsubmit={saveEdit}>
          <input class="input" aria-label="Titel" bind:value={editTitle} />
          <TodoFields
            bind:dueDate={editDue}
            bind:assignee={editAssignee}
            bind:notes={editNotes}
            {members}
            {me}
            idPrefix="edit-{todo.id}"
          />
          <div class="row actions">
            <button class="button" type="submit" disabled={busy || !editTitle.trim()}>Speichern</button>
            <button class="button secondary" type="button" onclick={() => (editingId = null)}>Abbrechen</button>
            <button class="button danger" type="button" disabled={busy} onclick={() => remove(todo.id)}>Löschen</button>
          </div>
        </form>
      </fieldset>
    {:else}
      <button
        class="check"
        type="button"
        aria-label={todo.is_done ? `${todo.title} wieder öffnen` : `${todo.title} erledigen`}
        aria-pressed={todo.is_done}
        disabled={busy || !network.online}
        onclick={() => perform(() => setTodoDone(todo.id, !todo.is_done))}
      >
        <Icon name={todo.is_done ? 'circleCheck' : 'circle'} />
      </button>
      <div class="body">
        <button class="content" type="button" aria-expanded={expanded} onclick={() => toggle(todo.id)}>
          <span class="head">
            <span class="title">{todo.title}</span>
            <span class="chevron" class:open={expanded}><Icon name="chevron" size={18} /></span>
          </span>
          <span class="meta">
            {#if todo.due_date}
              <span class:overdue>{formatRelativeDay(todo.due_date, today)}</span>
            {/if}
            <span>{assigneeLabel(todo.assigned_to, me, members)}</span>
          </span>
          {#if todo.notes && !expanded}<span class="notes">{todo.notes}</span>{/if}
        </button>
        {#if expanded}
          <!-- Not inside the button, so the text can be selected and copied. -->
          {#if todo.notes}<p class="notes-full">{todo.notes}</p>{/if}
          <div class="expanded-actions">
            <button class="button secondary edit-button" type="button" disabled={!network.online} onclick={() => startEdit(todo)}>
              <Icon name="edit" size={18} />
              Bearbeiten
            </button>
          </div>
        {/if}
      </div>
    {/if}
  </li>
{/snippet}

{#if todos.data === undefined}
  <p class="muted">{todos.error ? `Laden fehlgeschlagen: ${todos.error}` : 'Lädt …'}</p>
{:else}
  {#if openCount === 0}
    <p class="muted empty">{filter === 'mine' ? 'Keine offenen To-dos für dich.' : 'Keine offenen To-dos.'}</p>
  {/if}

  {#each sections as section (section.key)}
    {#if section.items.length > 0}
      <section class:overdue-section={section.key === 'overdue'}>
        <h2>{section.title}</h2>
        <ul class="card">
          {#each section.items as todo (todo.id)}
            {@render todoItem(todo, section.key === 'overdue')}
          {/each}
        </ul>
      </section>
    {/if}
  {/each}

  {#if groups.done.length > 0}
    <details>
      <summary>Erledigt ({groups.done.length})</summary>
      <ul class="card">
        {#each groups.done as todo (todo.id)}
          {@render todoItem(todo, false)}
        {/each}
      </ul>
    </details>
  {/if}
{/if}

<style>
  .filter {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 2px;
    margin-bottom: 12px;
    padding: 2px;
    border-radius: 10px;
    background: var(--surface-2);
  }

  .filter button {
    min-height: 34px;
    border: 0;
    border-radius: 8px;
    background: none;
    color: var(--muted);
    font-size: 15px;
  }

  .filter button[aria-pressed='true'] {
    background: var(--surface);
    color: var(--text);
    font-weight: 600;
    box-shadow: 0 1px 2px rgb(0 0 0 / 0.12);
  }

  .add {
    display: grid;
    gap: 8px;
    margin-bottom: 16px;
  }

  .row {
    display: flex;
    gap: 8px;
  }

  .icon-button {
    flex: 0 0 44px;
    padding: 0;
  }

  .link {
    justify-self: start;
    padding: 2px 0;
    border: 0;
    background: none;
    color: var(--accent);
    font-size: 15px;
  }

  .error {
    color: var(--danger);
  }

  .empty {
    margin: 24px 0;
    text-align: center;
  }

  section,
  details {
    margin-bottom: 16px;
  }

  h2,
  summary {
    margin: 0 0 6px 4px;
    color: var(--muted);
    font-size: 13px;
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
  }

  .overdue-section h2 {
    color: var(--danger);
  }

  ul {
    margin: 0;
    padding: 0 16px;
    list-style: none;
  }

  li {
    display: flex;
    align-items: flex-start;
    gap: 6px;
    min-height: 52px;
  }

  li + li {
    border-top: 1px solid var(--border);
  }

  .check {
    display: grid;
    place-items: center;
    width: 36px;
    height: 48px;
    margin-left: -6px;
    padding: 0;
    border: 0;
    background: none;
    color: var(--muted);
  }

  li.done .check {
    color: var(--accent);
  }

  .body {
    flex: 1;
    min-width: 0;
  }

  .content {
    display: grid;
    width: 100%;
    gap: 2px;
    padding: 12px 0;
    border: 0;
    background: none;
    text-align: left;
  }

  .head {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: 8px;
  }

  .title {
    overflow-wrap: anywhere;
  }

  .chevron {
    display: grid;
    flex: none;
    padding-top: 2px;
    color: var(--muted);
    transition: transform 0.15s ease;
  }

  .chevron.open {
    transform: rotate(180deg);
  }

  li.done .title {
    color: var(--muted);
    text-decoration: line-through;
  }

  .meta {
    display: flex;
    gap: 10px;
    color: var(--muted);
    font-size: 14px;
  }

  .overdue {
    color: var(--danger);
    font-weight: 600;
  }

  /* Preview: at most two lines, then «…» */
  .notes {
    display: -webkit-box;
    overflow: hidden;
    color: var(--muted);
    font-size: 14px;
    white-space: pre-line;
    overflow-wrap: anywhere;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
  }

  .notes-full {
    margin: -4px 0 0;
    font-size: 16px;
    line-height: 1.45;
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }

  .expanded-actions {
    display: flex;
    padding: 10px 0 12px;
  }

  .edit-button {
    min-height: 36px;
    padding: 0 14px;
    font-size: 15px;
  }

  .edit-wrap {
    flex: 1;
  }

  .edit {
    display: grid;
    gap: 8px;
    padding: 10px 0;
  }

  .actions .button {
    flex: 1;
    padding: 0 8px;
  }

  .danger {
    background: none;
    color: var(--danger);
  }
</style>
