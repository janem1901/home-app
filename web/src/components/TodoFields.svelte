<script lang="ts">
  import type { Member } from '../lib/todo-logic'

  let {
    dueDate = $bindable(''),
    assignee = $bindable(''),
    notes = $bindable(''),
    members,
    me,
    idPrefix,
  }: {
    /** "" = no due date */
    dueDate: string
    /** "" = both */
    assignee: string
    notes: string
    members: Member[]
    me: string
    idPrefix: string
  } = $props()

  const others = $derived(members.filter((member) => member.id !== me))

  // The note field grows with its text (up to a limit set in CSS), so a long note
  // can be read and edited without scrolling inside a two-line box.
  function autogrow(node: HTMLTextAreaElement) {
    const resize = () => {
      node.style.height = 'auto'
      node.style.height = `${node.scrollHeight + node.offsetHeight - node.clientHeight}px`
    }
    resize()
    node.addEventListener('input', resize)
    return () => node.removeEventListener('input', resize)
  }
</script>

<div class="row">
  <label class="field">
    <span>Fällig</span>
    <input id="{idPrefix}-due" class="input" type="date" bind:value={dueDate} />
  </label>
  <label class="field">
    <span>Für</span>
    <select id="{idPrefix}-assignee" class="input" bind:value={assignee}>
      <option value="">Beide</option>
      <option value={me}>Ich</option>
      {#each others as member (member.id)}
        <option value={member.id}>{member.display_name}</option>
      {/each}
    </select>
  </label>
</div>
<label class="field">
  <span>Notiz</span>
  <textarea id="{idPrefix}-notes" class="input notes" rows="2" bind:value={notes} {@attach autogrow}></textarea>
</label>

<style>
  .row {
    display: flex;
    gap: 8px;
  }

  .field {
    display: grid;
    flex: 1;
    gap: 4px;
    min-width: 0;
    color: var(--muted);
    font-size: 13px;
  }

  .field .input {
    color: var(--text);
    font-size: 17px;
  }

  .notes {
    min-height: 64px;
    max-height: 60vh;
    padding: 10px 12px;
    line-height: 1.45;
    resize: none;
  }
</style>
