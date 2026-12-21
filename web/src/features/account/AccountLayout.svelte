<script lang="ts">
  import type { Snippet } from 'svelte';
  import BookmarkIcon from '@lucide/svelte/icons/bookmark';
  import DatabaseIcon from '@lucide/svelte/icons/database';
  import EyeOffIcon from '@lucide/svelte/icons/eye-off';
  import FlagIcon from '@lucide/svelte/icons/flag';
  import ShieldCheckIcon from '@lucide/svelte/icons/shield-check';
  import SlidersHorizontalIcon from '@lucide/svelte/icons/sliders-horizontal';
  import UserIcon from '@lucide/svelte/icons/user';
  import { href, router } from '../../app/router.svelte';
  import { TID } from './testids';

  let { title, lead, wide = false, testid = TID.screen, children }: { title: string; lead?: string; wide?: boolean; testid?: string; children: Snippet } = $props();

  const ITEMS = [
    { key: 'profil', path: '/compte', label: 'Profil', icon: UserIcon },
    { key: 'securite', path: '/compte/securite', label: 'Sécurité', icon: ShieldCheckIcon },
    { key: 'preferences', path: '/compte/preferences', label: 'Préférences', icon: SlidersHorizontalIcon },
    { key: 'vues', path: '/compte/vues', label: 'Vues enregistrées', icon: BookmarkIcon },
    { key: 'signalements', path: '/compte/signalements', label: 'Mes signalements', icon: FlagIcon },
    { key: 'masques', path: '/compte/masques', label: 'Utilisateurs masqués', icon: EyeOffIcon },
    { key: 'donnees', path: '/compte/donnees', label: 'Mes données', icon: DatabaseIcon },
  ];
</script>

<div class="account" data-testid={testid}>
  <nav class="sub" aria-label="Mon compte">
    <p class="heading">Mon compte</p>
    <ul>
      {#each ITEMS as item (item.key)}
        <li>
          <a href={href(item.path)} class={{ active: router.path === item.path }} aria-current={router.path === item.path ? 'page' : undefined} data-testid={TID.nav(item.key)}>
            <item.icon size={16} aria-hidden="true" />
            <span>{item.label}</span>
          </a>
        </li>
      {/each}
    </ul>
  </nav>
  <div class={['main', { wide }]}>
    <header>
      <h1 tabindex="-1">{title}</h1>
      {#if lead}<p class="lead">{lead}</p>{/if}
    </header>
    {@render children()}
  </div>
</div>

<style>
  .account {
    display: grid;
    grid-template-columns: 200px minmax(0, 1fr);
    gap: var(--space-8);
    align-items: start;
    max-width: 1040px;
  }
  .sub {
    position: sticky;
    top: var(--space-4);
  }
  .heading {
    margin-bottom: var(--space-2);
    padding: 0 var(--space-2);
    color: var(--text-muted);
    font: var(--text-xs);
    letter-spacing: 0.04em;
    text-transform: uppercase;
  }
  ul {
    display: grid;
    gap: 2px;
    margin: 0;
    padding: 0;
    list-style: none;
  }
  a {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    height: var(--control-h);
    padding: 0 var(--space-2);
    border-radius: var(--radius-control);
    color: var(--text);
    font: var(--text-md);
    text-decoration: none;
  }
  a:hover {
    background: var(--hover);
  }
  a.active {
    background: var(--surface-selected);
    color: var(--primary);
    font-weight: 600;
  }
  .main {
    display: grid;
    gap: var(--space-6);
    max-width: 720px;
    min-width: 0;
  }
  .main.wide {
    max-width: none;
  }
  header {
    display: grid;
    gap: var(--space-1);
  }
  .lead {
    color: var(--text-muted);
  }
  @media (max-width: 900px) {
    .account {
      grid-template-columns: 168px minmax(0, 1fr);
      gap: var(--space-6);
    }
  }
</style>
