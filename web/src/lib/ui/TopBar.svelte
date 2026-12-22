<script lang="ts">
  import type { Snippet } from 'svelte';
  import SearchIcon from '@lucide/svelte/icons/search';
  import Kbd from './Kbd.svelte';

  let {
    onsearch,
    searchLabel = 'Rechercher ou commande…',
    leading,
    crumbs,
    trailing,
    testid = 'topbar',
  }: {
    onsearch: () => void;
    searchLabel?: string;
    leading?: Snippet;
    crumbs?: Snippet;
    trailing?: Snippet;
    testid?: string;
  } = $props();
</script>

<header class="topbar" data-testid={testid}>
  {@render leading?.()}
  <div class="crumbs">{@render crumbs?.()}</div>
  <button type="button" class="search" onclick={onsearch} data-testid="topbar.search" aria-haspopup="dialog" aria-keyshortcuts="Control+K Meta+K">
    <SearchIcon size={16} strokeWidth={1.75} aria-hidden="true" />
    <span class="ph">{searchLabel}</span>
    <Kbd keys="Mod+K" />
  </button>
  <div class="trailing">{@render trailing?.()}</div>
</header>

<style>
  .topbar {
    display: flex;
    align-items: center;
    gap: var(--space-4);
    height: var(--topbar-height);
    flex: none;
    padding: 0 var(--space-3) 0 var(--gutter);
    border-bottom: 1px solid var(--border);
    background: var(--surface);
  }
  .crumbs {
    flex: 1;
    min-width: 0;
  }
  .search {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    width: clamp(220px, 26vw, 360px);
    height: var(--control-h);
    padding: 0 var(--space-1) 0 var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    color: var(--text-muted);
    font: var(--text-md);
    text-align: left;
  }
  .search:hover {
    border-color: var(--control-border);
    color: var(--text);
  }
  .ph {
    flex: 1;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .trailing {
    display: flex;
    align-items: center;
    gap: var(--space-1);
  }
  @media (max-width: 767px) {
    .search .ph,
    .search :global(.kbd) {
      display: none;
    }
    .search {
      width: var(--control-h);
      justify-content: center;
      padding: 0;
    }
  }
</style>
