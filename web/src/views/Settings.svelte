<!-- Display name and ntfy topic follow in a later step of phase 3. -->
<script lang="ts">
  import { auth, signOut } from '../lib/auth.svelte'
</script>

<div class="settings">
  <p class="muted">
    Angemeldet als <strong>{auth.profile?.display_name ?? '…'}</strong>
    ({auth.session?.user.email})
  </p>
  <button class="button secondary" type="button" onclick={() => void signOut()}>Abmelden</button>
</div>

<style>
  .settings {
    display: grid;
    gap: 16px;
    justify-items: start;
  }

  p {
    margin: 0;
  }
</style>
