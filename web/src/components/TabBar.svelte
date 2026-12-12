<script lang="ts">
  import Icon, { type IconName } from './Icon.svelte'
  import { hrefFor, type RouteName } from '../lib/routes'

  let { current }: { current: RouteName } = $props()

  const TABS: { route: RouteName; label: string; icon: IconName }[] = [
    { route: 'heute', label: 'Heute', icon: 'home' },
    { route: 'einkauf', label: 'Einkauf', icon: 'bag' },
    { route: 'todos', label: 'To-dos', icon: 'check' },
    { route: 'essen', label: 'Essen', icon: 'meal' },
    { route: 'klima', label: 'Klima', icon: 'thermometer' },
  ]
</script>

<nav aria-label="Hauptnavigation">
  {#each TABS as tab (tab.route)}
    <a href={hrefFor(tab.route)} aria-current={tab.route === current ? 'page' : undefined}>
      <Icon name={tab.icon} />
      <span>{tab.label}</span>
    </a>
  {/each}
</nav>

<style>
  nav {
    position: fixed;
    inset: auto 0 0 0;
    z-index: 10;
    display: grid;
    grid-template-columns: repeat(5, 1fr);
    height: calc(var(--tabbar-height) + env(safe-area-inset-bottom));
    padding: 4px max(8px, env(safe-area-inset-left)) env(safe-area-inset-bottom)
      max(8px, env(safe-area-inset-right));
    border-top: 1px solid var(--border);
    background: color-mix(in srgb, var(--bg) 88%, transparent);
    backdrop-filter: blur(14px);
    -webkit-backdrop-filter: blur(14px);
  }

  a {
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 2px;
    color: var(--muted);
    font-size: 11px;
    text-decoration: none;
  }

  a[aria-current='page'] {
    color: var(--accent);
    font-weight: 600;
  }
</style>
