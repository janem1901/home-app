<script lang="ts">
  import { authErrorMessage, isPlausibleCode, normaliseCode } from '../lib/auth-errors'
  import { requestCode, verifyCode } from '../lib/auth.svelte'

  const LAST_EMAIL_KEY = 'home-app:last-email'

  function readLastEmail(): string {
    try {
      return localStorage.getItem(LAST_EMAIL_KEY) ?? ''
    } catch {
      return ''
    }
  }

  let email = $state(readLastEmail())
  let code = $state('')
  let step = $state<'email' | 'code'>('email')
  let busy = $state(false)
  let error = $state<string | null>(null)

  async function sendCode(event: SubmitEvent) {
    event.preventDefault()
    busy = true
    error = null
    const address = email.trim().toLowerCase()
    const { error: failure } = await requestCode(address)
    busy = false
    if (failure) {
      error = authErrorMessage(failure)
      return
    }
    email = address
    try {
      localStorage.setItem(LAST_EMAIL_KEY, address)
    } catch {
      // Storage may be unavailable (private mode); the login still works.
    }
    code = ''
    step = 'code'
  }

  async function confirmCode(event: SubmitEvent) {
    event.preventDefault()
    const token = normaliseCode(code)
    if (!isPlausibleCode(token)) {
      error = 'Der Code besteht aus 6 Ziffern.'
      return
    }
    busy = true
    error = null
    const { error: failure } = await verifyCode(email, token)
    busy = false
    if (failure) {
      error = authErrorMessage(failure)
    }
    // On success the auth state changes and the app switches to «Heute».
  }

  function changeEmail() {
    step = 'email'
    error = null
  }
</script>

<div class="login">
  {#if step === 'email'}
    <p class="muted">Du erhältst einen Code per E-Mail. Damit meldest du dich an, ohne Passwort.</p>
    <form onsubmit={sendCode}>
      <label for="email">E-Mail-Adresse</label>
      <input
        id="email"
        class="input"
        type="email"
        autocomplete="email"
        inputmode="email"
        required
        bind:value={email}
      />
      <button class="button" type="submit" disabled={busy || !email.trim()}>
        {busy ? 'Wird gesendet …' : 'Code senden'}
      </button>
    </form>
  {:else}
    <p class="muted">Wir haben einen Code an <strong>{email}</strong> geschickt.</p>
    <form onsubmit={confirmCode}>
      <label for="code">Code aus der E-Mail</label>
      <input
        id="code"
        class="input code"
        type="text"
        inputmode="numeric"
        autocomplete="one-time-code"
        maxlength="12"
        required
        bind:value={code}
      />
      <button class="button" type="submit" disabled={busy || !code.trim()}>
        {busy ? 'Wird geprüft …' : 'Anmelden'}
      </button>
    </form>
    <button class="link" type="button" onclick={changeEmail}>Andere E-Mail-Adresse oder neuen Code</button>
  {/if}

  {#if error}
    <p class="error" role="alert">{error}</p>
  {/if}
</div>

<style>
  .login {
    display: grid;
    gap: 16px;
    max-width: 420px;
    padding-top: 8px;
  }

  p {
    margin: 0;
  }

  form {
    display: grid;
    gap: 10px;
  }

  label {
    font-weight: 600;
  }

  .code {
    font-size: 24px;
    letter-spacing: 0.3em;
    font-variant-numeric: tabular-nums;
  }

  .link {
    justify-self: start;
    padding: 8px 0;
    border: 0;
    background: none;
    color: var(--accent);
  }

  .error {
    color: var(--danger);
  }
</style>
