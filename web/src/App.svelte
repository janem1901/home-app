<script lang="ts">
  import type { Component } from 'svelte'
  import Icon from './components/Icon.svelte'
  import TabBar from './components/TabBar.svelte'
  import { auth, signOut } from './lib/auth.svelte'
  import { network } from './lib/network.svelte'
  import { navigate, router } from './lib/router.svelte'
  import { hrefFor, TITLES, type RouteName } from './lib/routes'
  import Login from './views/Login.svelte'
  import Meals from './views/Meals.svelte'
  import Settings from './views/Settings.svelte'
  import Shopping from './views/Shopping.svelte'
  import Today from './views/Today.svelte'
  import Todos from './views/Todos.svelte'
  import Weather from './views/Weather.svelte'

  const VIEWS: Record<RouteName, Component> = {
    heute: Today,
    einkauf: Shopping,
    todos: Todos,
    essen: Meals,
    klima: Weather,
    einstellungen: Settings,
    login: Login,
  }

  const View = $derived(VIEWS[router.route])
  const signedIn = $derived(auth.session !== null)
  const showNavigation = $derived(signedIn && auth.profileError === null && router.route !== 'login')

  // Only signed-in household members get past the login.
  $effect(() => {
    if (!auth.ready) return
    if (!signedIn && router.route !== 'login') {
      navigate('login', { replace: true })
    } else if (signedIn && router.route === 'login') {
      navigate('heute', { replace: true })
    }
  })

  $effect(() => {
    document.title = `${TITLES[router.route]} · Home`
  })
</script>

{#if auth.ready}
  <header>
    <h1>{TITLES[router.route]}</h1>
    {#if showNavigation && router.route !== 'einstellungen'}
      <a class="settings" href={hrefFor('einstellungen')} aria-label="Einstellungen">
        <Icon name="gear" />
      </a>
    {/if}
  </header>

  <main class:with-tabbar={showNavigation}>
    {#if !network.online && signedIn}
      <p class="offline" role="status">Offline: Du siehst den letzten Stand. Bearbeiten ist gesperrt.</p>
    {/if}
    {#if signedIn && auth.profileError}
      <div class="card blocked" role="alert">
        <p>{auth.profileError}</p>
        <button class="button secondary" type="button" onclick={() => void signOut()}>Abmelden</button>
      </div>
    {:else if signedIn === (router.route !== 'login')}
      <View />
    {/if}
  </main>

  {#if showNavigation}
    <TabBar current={router.route} />
  {/if}
{/if}

<style>
  header {
    position: sticky;
    top: 0;
    z-index: 10;
    display: flex;
    align-items: center;
    justify-content: space-between;
    min-height: calc(var(--header-height) + env(safe-area-inset-top));
    padding: env(safe-area-inset-top) max(16px, env(safe-area-inset-right)) 0
      max(16px, env(safe-area-inset-left));
    background: color-mix(in srgb, var(--bg) 88%, transparent);
    backdrop-filter: blur(14px);
    -webkit-backdrop-filter: blur(14px);
  }

  h1 {
    margin: 0;
    font-size: 26px;
    letter-spacing: -0.01em;
  }

  .settings {
    display: grid;
    place-items: center;
    width: 44px;
    height: 44px;
    margin-right: -10px;
    color: var(--muted);
  }

  main {
    max-width: 640px;
    margin: 0 auto;
    padding: 8px max(16px, env(safe-area-inset-right)) 24px max(16px, env(safe-area-inset-left));
  }

  main.with-tabbar {
    padding-bottom: calc(var(--tabbar-height) + env(safe-area-inset-bottom) + 24px);
  }

  .offline {
    margin: 0 0 12px;
    padding: 8px 12px;
    border-radius: var(--radius);
    background: var(--warning-bg);
    color: var(--warning);
    font-size: 15px;
    font-weight: 600;
  }

  .blocked {
    display: grid;
    gap: 12px;
    justify-items: start;
  }

  .blocked p {
    margin: 0;
  }
</style>
