<script lang="ts">
  import { auth, signOut, updateDisplayName } from '../lib/auth.svelte'
  import { network } from '../lib/network.svelte'
  import { notificationSettings, removeTopic, saveTopic } from '../lib/notifications.svelte'
  import { generateTopic, isValidDisplayName, isValidTopic } from '../lib/settings-logic'

  notificationSettings.start()

  // Display name
  let name = $state(auth.profile?.display_name ?? '')
  let nameLoaded = auth.profile !== null
  let nameMessage = $state<string | null>(null)
  $effect(() => {
    if (!nameLoaded && auth.profile) {
      name = auth.profile.display_name
      nameLoaded = true
    }
  })
  const nameChanged = $derived(name.trim() !== (auth.profile?.display_name ?? ''))

  // ntfy topic
  let topic = $state('')
  let topicLoaded = false
  let topicMessage = $state<string | null>(null)
  const storedTopic = $derived(notificationSettings.data?.topic ?? null)
  const topicChanged = $derived(topic.trim() !== (storedTopic ?? ''))
  const topicValid = $derived(topic.trim() === '' || isValidTopic(topic.trim()))

  $effect(() => {
    // Fill the field once the stored topic is known; later edits stay untouched.
    if (!topicLoaded && notificationSettings.data !== undefined) {
      topic = storedTopic ?? ''
      topicLoaded = true
    }
  })

  let busy = $state(false)

  async function saveName(event: SubmitEvent) {
    event.preventDefault()
    if (!isValidDisplayName(name)) {
      nameMessage = 'Der Anzeigename muss 1 bis 50 Zeichen lang sein.'
      return
    }
    busy = true
    try {
      await updateDisplayName(name.trim())
      name = name.trim()
      nameMessage = 'Gespeichert.'
    } catch (error) {
      nameMessage = `Speichern fehlgeschlagen: ${error instanceof Error ? error.message : String(error)}`
    } finally {
      busy = false
    }
  }

  async function saveNotification(event: SubmitEvent) {
    event.preventDefault()
    const value = topic.trim()
    if (!topicValid) return
    busy = true
    try {
      if (value === '') {
        await removeTopic()
        topicMessage = 'Benachrichtigungen ausgeschaltet.'
      } else {
        await saveTopic(value)
        topicMessage = 'Gespeichert. Abonniere das Thema jetzt in der ntfy-App.'
      }
    } catch (error) {
      topicMessage = `Speichern fehlgeschlagen: ${error instanceof Error ? error.message : String(error)}`
    } finally {
      busy = false
    }
  }

  function randomTopic() {
    topic = generateTopic()
    topicMessage = null
  }
</script>

<section>
  <h2>Profil</h2>
  <form class="card" onsubmit={saveName}>
    <label for="display-name">Anzeigename</label>
    <input id="display-name" class="input" autocomplete="nickname" disabled={!network.online} bind:value={name} />
    <div class="row">
      <button class="button" type="submit" disabled={busy || !network.online || !nameChanged}>Speichern</button>
      {#if nameMessage}<span class="message">{nameMessage}</span>{/if}
    </div>
  </form>
</section>

<section>
  <h2>Benachrichtigungen</h2>
  <form class="card" onsubmit={saveNotification}>
    <p class="muted">
      Wird dir eine Aufgabe zugewiesen, kommt eine Push-Nachricht über ntfy. Wähle ein zufälliges Thema und
      abonniere es in der ntfy-App. Wer das Thema kennt, kann mitlesen.
    </p>
    <label for="ntfy-topic">Persönliches ntfy-Thema</label>
    <input
      id="ntfy-topic"
      class="input topic"
      autocomplete="off"
      autocapitalize="off"
      spellcheck="false"
      placeholder="mindestens 20 Zeichen"
      disabled={!network.online || notificationSettings.data === undefined}
      bind:value={topic}
    />
    {#if !topicValid}
      <p class="invalid">Mindestens 20 Zeichen, nur Buchstaben, Ziffern, «-» und «_».</p>
    {/if}
    <div class="row">
      <button class="button secondary" type="button" disabled={!network.online} onclick={randomTopic}>Zufällig erzeugen</button>
      <button class="button" type="submit" disabled={busy || !network.online || !topicChanged || !topicValid}>
        Speichern
      </button>
    </div>
    {#if topicMessage}<p class="message">{topicMessage}</p>{/if}
  </form>
</section>

<section>
  <h2>Konto</h2>
  <div class="card account">
    <span class="muted">{auth.session?.user.email}</span>
    <button class="button secondary" type="button" onclick={() => void signOut()}>Abmelden</button>
  </div>
</section>

<style>
  section {
    margin-bottom: 20px;
  }

  h2 {
    margin: 0 0 6px 4px;
    color: var(--muted);
    font-size: 13px;
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
  }

  form,
  .account {
    display: grid;
    gap: 10px;
  }

  label {
    font-weight: 600;
  }

  p {
    margin: 0;
    font-size: 15px;
  }

  .topic {
    font-family: ui-monospace, 'SF Mono', Menlo, Consolas, monospace;
    font-size: 15px;
  }

  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .message {
    color: var(--muted);
    font-size: 15px;
  }

  .invalid {
    color: var(--danger);
  }

  .account {
    justify-items: start;
  }
</style>
