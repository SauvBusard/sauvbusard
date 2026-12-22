<script lang="ts" module>
  import type { Component } from 'svelte';

  export interface PaletteItem {
    id: string;
    label: string;
    hint?: string;
    icon?: Component;
    shortcut?: string;
    testid?: string;
    onselect: (mode: 'open' | 'panel') => void;
  }

  export interface PaletteGroup {
    id: string;
    label: string;
    items: PaletteItem[];
  }
</script>

<script lang="ts">
  import SearchIcon from '@lucide/svelte/icons/search';
  import CornerDownLeftIcon from '@lucide/svelte/icons/corner-down-left';
  import Kbd from './Kbd.svelte';
  import { enterModal } from './toasts.svelte';

  let {
    open = $bindable(false),
    query = $bindable(''),
    groups,
    loading = false,
    status = '',
    placeholder = 'Rechercher une page, une action, une marque, un nid…',
  }: {
    open?: boolean;
    query?: string;
    groups: PaletteGroup[];
    loading?: boolean;
    status?: string;
    placeholder?: string;
  } = $props();

  const id = $props.id();
  let dialog = $state<HTMLDialogElement>();
  let input = $state<HTMLInputElement>();
  let active = $state(0);
  let opener: Element | null = null;

  const flat = $derived(groups.flatMap((g) => g.items));
  const total = $derived(flat.length);

  $effect(() => {
    void query;
    active = 0;
  });

  $effect(() => {
    if (!dialog) return;
    if (open && !dialog.open) {
      opener = document.activeElement;
      dialog.showModal();
      leaveModal = enterModal(dialog);
      input?.focus();
      input?.select();
    } else if (!open && dialog.open) dialog.close();
  });

  let leaveModal: (() => void) | null = null;

  $effect(() => () => leaveModal?.());

  function onclose() {
    leaveModal?.();
    leaveModal = null;
    open = false;
    if (opener instanceof HTMLElement && opener.isConnected) opener.focus();
    opener = null;
  }

  function choose(item: PaletteItem | undefined, mode: 'open' | 'panel') {
    if (!item) return;
    opener = null;
    dialog?.close();
    item.onselect(mode);
  }

  function onkeydown(e: KeyboardEvent) {
    if (e.key === 'ArrowDown') active = total ? (active + 1) % total : 0;
    else if (e.key === 'ArrowUp') active = total ? (active - 1 + total) % total : 0;
    else if (e.key === 'Home' && e.ctrlKey) active = 0;
    else if (e.key === 'End' && e.ctrlKey) active = Math.max(0, total - 1);
    else if (e.key === 'Enter') choose(flat[active], e.ctrlKey || e.metaKey ? 'panel' : 'open');
    else return;
    e.preventDefault();
    queueMicrotask(() => dialog?.querySelector(`#${CSS.escape(`${id}-opt-${active}`)}`)?.scrollIntoView({ block: 'nearest' }));
  }

  const indexed = $derived.by(() => {
    let n = 0;
    return groups.map((g) => ({ ...g, entries: g.items.map((item) => ({ item, i: n++ })) }));
  });
</script>

<dialog
  bind:this={dialog}
  class="palette"
  aria-label="Palette de commandes"
  data-testid="palette.dialog"
  {onclose}
  onclick={(e) => {
    if (e.target === dialog) dialog?.close();
  }}
>
  <div class="search">
    <SearchIcon size={18} strokeWidth={1.75} aria-hidden="true" />
    <input
      bind:this={input}
      bind:value={query}
      type="text"
      role="combobox"
      aria-expanded="true"
      aria-controls="{id}-list"
      aria-activedescendant={total ? `${id}-opt-${active}` : undefined}
      aria-autocomplete="list"
      aria-label="Rechercher ou saisir une commande"
      autocomplete="off"
      spellcheck="false"
      {placeholder}
      data-testid="palette.input"
      {onkeydown}
    />
    {#if loading}<span class="loading">Recherche…</span>{/if}
    <Kbd keys="Escape" />
  </div>
  <div class="list" id="{id}-list" role="listbox" aria-label="Résultats">
    {#each indexed as group (group.id)}
      {#if group.entries.length}
        <div role="group" aria-labelledby="{id}-g-{group.id}">
          <div class="group" id="{id}-g-{group.id}" role="presentation">{group.label}</div>
          {#each group.entries as { item, i } (item.id)}
            <div
              id="{id}-opt-{i}"
              role="option"
              tabindex="-1"
              aria-selected={i === active}
              class="option"
              data-testid={item.testid}
              onpointermove={() => (active = i)}
              onclick={(e) => choose(item, e.ctrlKey || e.metaKey ? 'panel' : 'open')}
              onkeydown={() => {}}
            >
              <span class="ic">{#if item.icon}<item.icon size={16} strokeWidth={1.75} aria-hidden="true" />{/if}</span>
              <span class="lbl">{item.label}</span>
              {#if item.hint}<span class="hint">{item.hint}</span>{/if}
              {#if item.shortcut}<Kbd keys={item.shortcut} />{/if}
              {#if i === active}<span class="enter" aria-hidden="true"><CornerDownLeftIcon size={14} strokeWidth={1.75} /></span>{/if}
            </div>
          {/each}
        </div>
      {/if}
    {/each}
    {#if !total}
      <p class="empty" data-testid="palette.empty">{loading ? 'Recherche…' : 'Aucun résultat.'}</p>
    {/if}
  </div>
  <footer>
    <span><Kbd keys="ArrowUp" /><Kbd keys="ArrowDown" /> naviguer</span>
    <span><Kbd keys="Enter" /> ouvrir</span>
    <span><Kbd keys="Mod+Enter" /> ouvrir dans le panneau</span>
    <span class="sr-only" role="status" aria-live="polite">{status}</span>
  </footer>
</dialog>

<style>
  .palette {
    width: min(640px, calc(100vw - 32px));
    margin-top: 12vh;
    padding: 0;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    color: var(--text);
    box-shadow: var(--shadow-3);
    overflow: hidden;
  }
  .palette[open] {
    display: flex;
    flex-direction: column;
    animation: enter var(--dur-dialog) var(--ease);
  }
  .palette::backdrop {
    background: var(--scrim);
  }
  .search {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    height: 52px;
    padding: 0 var(--space-4);
    border-bottom: 1px solid var(--border);
    color: var(--text-muted);
  }
  input {
    flex: 1;
    height: 100%;
    border: 0;
    background: transparent;
    color: var(--text);
    font: var(--text-lg);
  }
  input:focus-visible {
    outline: none;
  }
  .loading {
    font: var(--text-xs);
  }
  .list {
    max-height: min(420px, 55vh);
    overflow-y: auto;
    padding: var(--space-1) var(--space-2) var(--space-2);
  }
  .group {
    padding: var(--space-3) var(--space-2) var(--space-1);
    font: 600 0.6875rem/1rem var(--font-sans);
    letter-spacing: 0.06em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  .option {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    height: 36px;
    padding: 0 var(--space-2);
    border-radius: var(--radius-control);
    cursor: pointer;
  }
  .option[aria-selected='true'] {
    background: var(--surface-selected);
    box-shadow: inset 2px 0 0 var(--primary);
  }
  .ic {
    display: inline-flex;
    width: 16px;
    color: var(--text-muted);
  }
  .lbl {
    flex: 0 1 auto;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .hint {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .lbl + :global(.kbd),
  .lbl + .enter {
    margin-left: auto;
  }
  .enter {
    display: inline-flex;
    color: var(--text-muted);
  }
  .empty {
    padding: var(--space-6) var(--space-2);
    text-align: center;
    color: var(--text-muted);
  }
  footer {
    display: flex;
    gap: var(--space-4);
    padding: var(--space-2) var(--space-4);
    border-top: 1px solid var(--border);
    background: var(--surface-muted);
    font: var(--text-xs);
    color: var(--text-muted);
  }
  footer span {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
  }
  @keyframes enter {
    from {
      opacity: 0;
      transform: translateY(-4px);
    }
  }
</style>
