<script lang="ts">
  import PlusIcon from '@lucide/svelte/icons/plus';
  import XIcon from '@lucide/svelte/icons/x';
  import SearchIcon from '@lucide/svelte/icons/search';
  import Menu, { type MenuItem } from '../ui/Menu.svelte';
  import Popover from '../ui/Popover.svelte';
  import Button from '../ui/Button.svelte';
  import { isTypingTarget } from '../ui/keys';
  import { formatInt } from '../ui/format';
  import { setParams } from '../url';
  import FilterEditor from './FilterEditor.svelte';
  import { chipLabel, clearFilterParams, filterParamChanges, filtersForKinds, readFilterValues, type FilterDef, type ListEntity } from './filters';
  import { FILTERS } from './testids';
  import { currentParams, param } from './urlstate.svelte';

  let {
    kind,
    kinds,
    count = null,
    noun,
    loading = false,
  }: { kind: ListEntity; kinds?: ListEntity[]; count?: number | null; noun: [string, string]; loading?: boolean } = $props();

  const scope = $derived(kinds ?? [kind]);
  const defs = $derived(filtersForKinds(scope));
  const values = $derived(readFilterValues(currentParams(), defs));
  const active = $derived(defs.filter((d) => values[d.key] !== undefined));
  let adding = $state<string | null>(null);
  let openKey = $state<string | null>(null);
  let barWidth = $state(0);
  let bar = $state<HTMLElement>();
  let input = $state<HTMLInputElement>();
  let text = $state(param('q') ?? '');
  let timer: ReturnType<typeof setTimeout> | null = null;

  const chips = $derived.by(() => {
    const list = [...active];
    const extra = defs.find((d) => d.key === adding);
    if (extra && !list.includes(extra)) list.push(extra);
    return list;
  });
  const capacity = $derived(Math.max(1, Math.floor((barWidth - 460) / 150)));
  const inline = $derived(chips.slice(0, capacity));
  const hidden = $derived(chips.slice(capacity));
  const hasAny = $derived(active.length > 0 || text !== '');

  $effect(() => {
    const url = param('q') ?? '';
    if (url !== text && !timer) text = url;
  });

  $effect(() => {
    if (!bar) return;
    const ro = new ResizeObserver(([entry]) => (barWidth = entry?.contentRect.width ?? 0));
    ro.observe(bar);
    return () => ro.disconnect();
  });

  $effect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== '/' || e.ctrlKey || e.metaKey || e.altKey || isTypingTarget(e.target)) return;
      e.preventDefault();
      input?.focus();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  });

  function onText(e: Event) {
    text = (e.currentTarget as HTMLInputElement).value;
    if (timer) clearTimeout(timer);
    timer = setTimeout(() => {
      timer = null;
      setParams({ q: text.trim() || null }, 'push');
    }, 150);
  }

  function addFilter(def: FilterDef) {
    if (def.kind === 'toggle') {
      setParams(filterParamChanges(def, '1'), 'push');
      return;
    }
    adding = def.key;
    openKey = def.key;
  }

  function remove(def: FilterDef) {
    setParams(filterParamChanges(def, null), 'push');
    if (adding === def.key) adding = null;
    if (openKey === def.key) openKey = null;
  }

  function clearAll() {
    if (timer) clearTimeout(timer);
    timer = null;
    text = '';
    adding = null;
    setParams(clearFilterParams(scope), 'push');
  }

  const addItems = $derived<MenuItem[]>(
    defs
      .filter((d) => values[d.key] === undefined && (d.available?.() ?? true))
      .map((d) => ({ id: d.key, label: d.label, testid: FILTERS.option(`add.${d.key}`), onselect: () => addFilter(d) })),
  );

  const countText = $derived(count === null ? '' : `${formatInt(count)} ${count === 1 ? noun[0] : noun[1]}`);
</script>

<div class="bar" role="search" aria-label="Filtres" bind:this={bar} data-testid={FILTERS.bar}>
  <div class="chips">
    {#each inline as def (def.key)}
      {@render chip(def)}
    {/each}
    {#if hidden.length}
      <Popover label="Autres filtres" testid={FILTERS.more}>
        {#snippet trigger({ toggle, expanded, controls })}
          <button type="button" class="chip more" aria-expanded={expanded} aria-controls={controls} onclick={toggle} data-testid={FILTERS.more}>
            + {hidden.length} {hidden.length === 1 ? 'filtre' : 'filtres'}
          </button>
        {/snippet}
        <div class="hidden-list">
          {#each hidden as def (def.key)}
            <div class="hidden-row">
              <span>{values[def.key] !== undefined ? chipLabel(def, values[def.key]!) : def.label}</span>
              <button type="button" class="x" aria-label="Retirer le filtre {def.label}" onclick={() => remove(def)}><XIcon size={14} aria-hidden="true" /></button>
            </div>
          {/each}
        </div>
      </Popover>
    {/if}
    {#if addItems.length}
      <Menu items={addItems} label="Ajouter un filtre" align="start">
        {#snippet trigger({ props })}
          <button type="button" class="chip add" aria-label="Ajouter un filtre" {...props} data-testid={FILTERS.add}>
            <PlusIcon size={14} strokeWidth={1.75} aria-hidden="true" />
            <span>Filtre</span>
          </button>
        {/snippet}
      </Menu>
    {/if}
  </div>

  <div class="tail">
    {#if hasAny}
      <Button variant="quiet" size="sm" onclick={clearAll} testid={FILTERS.clear}>Effacer les filtres</Button>
    {/if}
    <label class="text">
      <SearchIcon size={14} strokeWidth={1.75} aria-hidden="true" />
      <span class="sr-only">Filtre texte</span>
      <input bind:this={input} type="search" placeholder="Filtrer (/)" value={text} oninput={onText} autocomplete="off" data-testid={FILTERS.text} />
    </label>
    {#if count !== null}
      <span class={['count', { loading }]} role="status" aria-live="polite" data-testid={FILTERS.count}>{countText}</span>
    {/if}
  </div>
</div>

{#snippet chip(def: FilterDef)}
  <span class={['chipwrap', { draft: values[def.key] === undefined }]}>
    <Popover
      label={def.label}
      bind:open={() => openKey === def.key, (v) => {
        if (v) openKey = def.key;
        else if (openKey === def.key) {
          openKey = null;
          if (adding === def.key && values[def.key] === undefined) adding = null;
        }
      }}
    >
      {#snippet trigger({ toggle, expanded, controls })}
        <button type="button" class="chip main" aria-expanded={expanded} aria-controls={controls} onclick={toggle} data-testid={FILTERS.chip(def.key)}>
          {values[def.key] !== undefined ? chipLabel(def, values[def.key]!) : `${def.label} : …`}
        </button>
      {/snippet}
      {#snippet children({ close })}
        <FilterEditor {def} value={values[def.key] ?? ''} onclose={close} />
      {/snippet}
    </Popover>
    <button type="button" class="x" aria-label="Retirer le filtre {def.label}" onclick={() => remove(def)} data-testid={FILTERS.chipRemove(def.key)}>
      <XIcon size={14} strokeWidth={1.75} aria-hidden="true" />
    </button>
  </span>
{/snippet}

<style>
  .bar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    flex-wrap: wrap;
    gap: var(--space-2) var(--space-3);
    flex: 1;
    min-width: 0;
    min-height: 28px;
  }
  .chips {
    display: flex;
    align-items: center;
    flex-wrap: wrap;
    gap: var(--space-2);
    min-width: 0;
  }
  .chipwrap {
    display: inline-flex;
    align-items: stretch;
    border: 1px solid var(--control-border);
    border-radius: 999px;
    background: var(--surface);
    max-width: 240px;
  }
  .chipwrap.draft {
    border-style: dashed;
  }
  .chip {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    height: 26px;
    padding: 0 var(--space-2) 0 var(--space-3);
    border: 0;
    background: transparent;
    color: var(--text);
    font: var(--text-sm);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
    cursor: pointer;
    border-radius: 999px;
  }
  .chip.main {
    display: block;
    line-height: 26px;
    max-width: 200px;
  }
  .chip.add,
  .chip.more {
    border: 1px dashed var(--control-border);
    color: var(--text-muted);
    padding: 0 var(--space-3);
  }
  .chip:hover {
    background: var(--surface-selected);
  }
  .x {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 24px;
    border: 0;
    border-radius: 999px;
    background: transparent;
    color: var(--text-muted);
    cursor: pointer;
  }
  .x:hover {
    color: var(--text);
    background: var(--surface-selected);
  }
  .tail {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    flex-shrink: 0;
    margin-left: auto;
    justify-content: flex-end;
  }
  .text {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    height: 28px;
    padding: 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text-muted);
  }
  .text:focus-within {
    outline: 2px solid var(--focus);
    outline-offset: 0;
  }
  .text input {
    width: 160px;
    border: 0;
    outline: 0;
    background: transparent;
    color: var(--text);
    font: var(--text-sm);
  }
  .count {
    min-width: 72px;
    color: var(--text-muted);
    font: var(--text-sm);
    font-variant-numeric: tabular-nums;
    text-align: right;
  }
  .hidden-list {
    display: grid;
    min-width: 220px;
    padding: var(--space-1);
  }
  .hidden-row {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2);
    padding: 0 var(--space-2);
    font: var(--text-sm);
  }
</style>
