<script lang="ts">
  import Icon from '../components/Icon.svelte'
  import {
    cleanInput,
    defaultCategoryId,
    doneCount,
    groupItems,
    type Item,
  } from '../lib/shopping-logic'
  import { network } from '../lib/network.svelte'
  import { addItem, deleteItem, removeDone, setDone, shopping, updateItem } from '../lib/shopping.svelte'

  shopping.start()

  const categories = $derived(shopping.data?.categories ?? [])
  const items = $derived(shopping.data?.items ?? [])
  const groups = $derived(groupItems(categories, items))
  const done = $derived(doneCount(items))

  // New item
  let name = $state('')
  let quantity = $state('')
  let categoryId = $state<string | undefined>(undefined)
  const selectedCategory = $derived(categoryId ?? defaultCategoryId(categories) ?? '')

  // Item being edited
  let editingId = $state<string | null>(null)
  let editName = $state('')
  let editQuantity = $state('')
  let editCategory = $state('')

  let busy = $state(false)
  let actionError = $state<string | null>(null)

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

  async function add(event: SubmitEvent) {
    event.preventDefault()
    const input = cleanInput(name, quantity)
    if (!input.name || !selectedCategory) return
    if (await perform(() => addItem({ ...input, category_id: selectedCategory }))) {
      name = ''
      quantity = ''
      categoryId = undefined
    }
  }

  function startEdit(item: Item) {
    editingId = item.id
    editName = item.name
    editQuantity = item.quantity ?? ''
    editCategory = item.category_id
  }

  async function saveEdit(event: SubmitEvent) {
    event.preventDefault()
    const input = cleanInput(editName, editQuantity)
    if (!editingId || !input.name) return
    const id = editingId
    if (await perform(() => updateItem(id, { ...input, category_id: editCategory }))) {
      editingId = null
    }
  }

  async function remove(id: string) {
    if (await perform(() => deleteItem(id))) {
      editingId = null
    }
  }

  async function clearDone() {
    const label = done === 1 ? '1 erledigten Artikel' : `${done} erledigte Artikel`
    if (confirm(`${label} von der Liste entfernen?`)) {
      await perform(removeDone)
    }
  }
</script>

<fieldset class="editable" disabled={!network.online}>
<form class="add card" onsubmit={add}>
  <label class="visually-hidden" for="new-name">Artikel</label>
  <input id="new-name" class="input" placeholder="Artikel hinzufügen" autocomplete="off" bind:value={name} />
  <div class="row">
    <label class="visually-hidden" for="new-quantity">Menge</label>
    <input id="new-quantity" class="input quantity" placeholder="Menge" autocomplete="off" bind:value={quantity} />
    <label class="visually-hidden" for="new-category">Kategorie</label>
    <select id="new-category" class="input" value={selectedCategory} onchange={(e) => (categoryId = e.currentTarget.value)}>
      {#each categories as category (category.id)}
        <option value={category.id}>{category.name}</option>
      {/each}
    </select>
    <button class="button icon-button" type="submit" disabled={busy || !name.trim()} aria-label="Hinzufügen">
      <Icon name="plus" />
    </button>
  </div>
</form>

{#if actionError}
  <p class="error" role="alert">{actionError}</p>
{/if}

{#if shopping.data === undefined}
  <p class="muted">{shopping.error ? `Laden fehlgeschlagen: ${shopping.error}` : 'Lädt …'}</p>
{:else if groups.length === 0}
  <p class="muted empty">Die Einkaufsliste ist leer.</p>
{:else}
  {#each groups as group (group.category.id)}
    <section>
      <h2>{group.category.name}</h2>
      <ul class="card">
        {#each group.items as item (item.id)}
          <li class:done={item.is_done}>
            {#if editingId === item.id}
              <form class="edit" onsubmit={saveEdit}>
                <input class="input" aria-label="Artikel" bind:value={editName} />
                <div class="row">
                  <input class="input quantity" aria-label="Menge" placeholder="Menge" bind:value={editQuantity} />
                  <select class="input" aria-label="Kategorie" bind:value={editCategory}>
                    {#each categories as category (category.id)}
                      <option value={category.id}>{category.name}</option>
                    {/each}
                  </select>
                </div>
                <div class="row actions">
                  <button class="button" type="submit" disabled={busy || !editName.trim()}>Speichern</button>
                  <button class="button secondary" type="button" onclick={() => (editingId = null)}>Abbrechen</button>
                  <button class="button danger" type="button" disabled={busy} onclick={() => remove(item.id)}>
                    Löschen
                  </button>
                </div>
              </form>
            {:else}
              <button
                class="toggle"
                type="button"
                aria-pressed={item.is_done}
                disabled={busy}
                onclick={() => perform(() => setDone(item.id, !item.is_done))}
              >
                <span class="check"><Icon name={item.is_done ? 'circleCheck' : 'circle'} /></span>
                <span class="name">{item.name}</span>
                {#if item.quantity}<span class="quantity-label">{item.quantity}</span>{/if}
              </button>
              <button class="edit-button" type="button" aria-label="{item.name} bearbeiten" onclick={() => startEdit(item)}>
                <Icon name="edit" size={20} />
              </button>
            {/if}
          </li>
        {/each}
      </ul>
    </section>
  {/each}

  {#if done > 0}
    <button class="button secondary clear" type="button" disabled={busy} onclick={clearDone}>
      Erledigte entfernen ({done})
    </button>
  {/if}
{/if}
</fieldset>

<style>
  .add {
    display: grid;
    gap: 8px;
    margin-bottom: 16px;
  }

  .row {
    display: flex;
    gap: 8px;
  }

  .quantity {
    flex: 0 0 34%;
  }

  select.input {
    flex: 1;
    min-width: 0;
  }

  .icon-button {
    flex: 0 0 44px;
    padding: 0;
  }

  .error {
    color: var(--danger);
  }

  .empty {
    margin-top: 24px;
    text-align: center;
  }

  section {
    margin-bottom: 16px;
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
    margin: 0;
    padding: 0 16px;
    list-style: none;
  }

  li {
    display: flex;
    align-items: center;
    min-height: 48px;
  }

  li + li {
    border-top: 1px solid var(--border);
  }

  .toggle {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 10px;
    min-height: 48px;
    padding: 0;
    border: 0;
    background: none;
    text-align: left;
  }

  .check {
    display: grid;
    color: var(--muted);
  }

  .name {
    flex: 1;
  }

  .quantity-label {
    color: var(--muted);
    font-size: 15px;
  }

  li.done .name,
  li.done .quantity-label {
    color: var(--muted);
    text-decoration: line-through;
  }

  li.done .check {
    color: var(--accent);
  }

  .edit-button {
    display: grid;
    place-items: center;
    width: 44px;
    height: 44px;
    margin-right: -10px;
    border: 0;
    background: none;
    color: var(--muted);
  }

  .edit {
    display: grid;
    flex: 1;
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

  .clear {
    width: 100%;
  }
</style>
