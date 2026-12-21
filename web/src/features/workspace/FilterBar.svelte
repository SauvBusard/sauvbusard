<script lang="ts">
  import PlusIcon from '@lucide/svelte/icons/plus';
  import SearchIcon from '@lucide/svelte/icons/search';
  import XIcon from '@lucide/svelte/icons/x';
  import ChevronRightIcon from '@lucide/svelte/icons/chevron-right';
  import ArrowLeftIcon from '@lucide/svelte/icons/arrow-left';
  import { NEST_STATUS_NAMES, SPECIES_NAMES } from '../../lib/map/labels';
  import { NEST_STATUSES, SPECIES_CODES } from '../../lib/map/palette';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import Popover from '../../lib/ui/Popover.svelte';
  import { isEmpty, type Filters } from './filters';
  import { TID } from './testids';

  type Key = 'species' | 'status' | 'season' | 'sector' | 'mine';

  let {
    filters,
    seasons,
    sectors,
    showStatus,
    onchange,
    textInput = $bindable(),
  }: {
    filters: Filters;
    seasons: string[];
    sectors: { id: string; name: string }[];
    showStatus: boolean;
    onchange: (next: Filters) => void;
    textInput?: HTMLInputElement;
  } = $props();

  let open = $state(false);
  let step = $state<Key | null>(null);
  let text = $state('');
  let timer: ReturnType<typeof setTimeout> | null = null;

  $effect(() => {
    if (filters.q !== text && document.activeElement !== textInput) text = filters.q;
    if (text === '' && filters.q === '') return;
  });

  const KEYS: { key: Key; label: string }[] = $derived([
    { key: 'species', label: 'Espèce' },
    ...(showStatus ? [{ key: 'status' as const, label: 'Statut' }] : []),
    { key: 'season', label: 'Saison' },
    { key: 'sector', label: 'Secteur' },
    { key: 'mine', label: 'Mes données' },
  ]);

  const sectorName = (id: string) => sectors.find((s) => s.id === id)?.name ?? 'Secteur inconnu';

  const chips = $derived(
    [
      filters.species.length && { key: 'species' as Key, label: 'Espèce', value: filters.species.map((c) => SPECIES_NAMES[c] ?? c).join(', ') },
      showStatus && filters.status.length && { key: 'status' as Key, label: 'Statut', value: filters.status.map((c) => NEST_STATUS_NAMES[c] ?? c).join(', ') },
      filters.season && { key: 'season' as Key, label: 'Saison', value: filters.season },
      filters.sector && { key: 'sector' as Key, label: 'Secteur', value: sectorName(filters.sector) },
      filters.mine && { key: 'mine' as Key, label: 'Mes données', value: 'Oui' },
    ].filter(Boolean) as { key: Key; label: string; value: string }[],
  );

  function toggle(list: string[], code: string): string[] {
    return list.includes(code) ? list.filter((c) => c !== code) : [...list, code];
  }

  function remove(key: Key) {
    const next = { ...filters };
    if (key === 'species') next.species = [];
    else if (key === 'status') next.status = [];
    else if (key === 'season') next.season = '';
    else if (key === 'sector') next.sector = '';
    else next.mine = false;
    onchange(next);
  }

  function pick(key: Key) {
    if (key === 'mine') {
      onchange({ ...filters, mine: true });
      open = false;
      return;
    }
    step = key;
  }

  function oninput() {
    if (timer) clearTimeout(timer);
    timer = setTimeout(() => onchange({ ...filters, q: text }), 200);
  }

  function clearAll() {
    text = '';
    onchange({ species: [], status: [], season: '', sector: '', q: '', mine: false });
  }

  $effect(() => {
    if (!open) step = null;
  });
</script>

<div class="bar" role="search" aria-label="Filtres" data-testid={TID.filters.bar}>
  <label class="text">
    <SearchIcon size={14} aria-hidden="true" />
    <span class="sr-only">Filtre texte</span>
    <input
      bind:this={textInput}
      bind:value={text}
      {oninput}
      type="search"
      placeholder="Filtrer…"
      autocomplete="off"
      spellcheck="false"
      data-testid={TID.filters.text}
    />
    <kbd aria-hidden="true">/</kbd>
  </label>

  <ul class="chips">
    {#each chips as chip (chip.key)}
      <li class="chip" data-testid={TID.filters.chip(chip.key)}>
        <button
          type="button"
          class="body"
          onclick={() => {
            open = true;
            if (chip.key !== 'mine') step = chip.key;
          }}
          title={`${chip.label} : ${chip.value}`}
        >
          <span class="k">{chip.label}</span>
          <span class="v">{chip.value}</span>
        </button>
        <button type="button" class="x" aria-label={`Retirer le filtre ${chip.label}`} onclick={() => remove(chip.key)} data-testid={TID.filters.chipRemove(chip.key)}>
          <XIcon size={12} aria-hidden="true" />
        </button>
      </li>
    {/each}
  </ul>

  <Popover bind:open label="Ajouter un filtre" width={248}>
    {#snippet trigger({ toggle: toggleOpen, expanded, controls })}
      <Button size="sm" variant="secondary" icon={PlusIcon} onclick={() => (open && step !== null ? (step = null) : toggleOpen())} aria-expanded={expanded} aria-controls={controls} testid={TID.filters.add}>Filtre</Button>
    {/snippet}
    {#snippet children({ close })}
      <div class="menu">
        {#if step === null}
          <ul role="list">
            {#each KEYS as k (k.key)}
              <li>
                <button type="button" class="row" onclick={() => pick(k.key)} data-testid={TID.filters.key(k.key)}>
                  <span>{k.label}</span>
                  {#if k.key !== 'mine'}<ChevronRightIcon size={14} aria-hidden="true" />{/if}
                </button>
              </li>
            {/each}
          </ul>
        {:else}
          <button type="button" class="back" onclick={() => (step = null)}>
            <ArrowLeftIcon size={14} aria-hidden="true" />
            {KEYS.find((k) => k.key === step)?.label}
          </button>
          <ul role="list" class="options">
            {#if step === 'species'}
              {#each SPECIES_CODES as code (code)}
                <li>
                  <Checkbox
                    checked={filters.species.includes(code)}
                    label={SPECIES_NAMES[code] ?? code}
                    testid={TID.filters.option(code)}
                    onchange={() => onchange({ ...filters, species: toggle(filters.species, code) })}
                  />
                </li>
              {/each}
            {:else if step === 'status'}
              {#each NEST_STATUSES as code (code)}
                <li>
                  <Checkbox
                    checked={filters.status.includes(code)}
                    label={NEST_STATUS_NAMES[code] ?? code}
                    testid={TID.filters.option(code)}
                    onchange={() => onchange({ ...filters, status: toggle(filters.status, code) })}
                  />
                </li>
              {/each}
            {:else if step === 'season'}
              {#each seasons as year (year)}
                <li>
                  <button
                    type="button"
                    class={['row', { on: filters.season === year }]}
                    onclick={() => {
                      onchange({ ...filters, season: year });
                      close();
                    }}
                    data-testid={TID.filters.option(year)}>{year}</button
                  >
                </li>
              {/each}
              {#if seasons.length === 0}<li class="none">Aucune saison</li>{/if}
            {:else if step === 'sector'}
              {#each sectors as s (s.id)}
                <li>
                  <button
                    type="button"
                    class={['row', { on: filters.sector === s.id }]}
                    onclick={() => {
                      onchange({ ...filters, sector: s.id });
                      close();
                    }}
                    data-testid={TID.filters.option(s.id)}>{s.name}</button
                  >
                </li>
              {/each}
              {#if sectors.length === 0}<li class="none">Aucun secteur</li>{/if}
            {/if}
          </ul>
        {/if}
      </div>
    {/snippet}
  </Popover>

  {#if !isEmpty(filters)}
    <Button size="sm" variant="quiet" onclick={clearAll} testid={TID.filters.clear}>Effacer les filtres</Button>
  {/if}
</div>

<style>
  .bar {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    min-height: var(--filterbar-height);
    padding: 0 var(--space-3);
    border-bottom: 1px solid var(--border);
    background: var(--surface);
    flex-wrap: wrap;
  }
  .text {
    position: relative;
    display: inline-flex;
    align-items: center;
    width: 220px;
    color: var(--text-muted);
  }
  .text :global(svg) {
    position: absolute;
    left: var(--space-2);
    pointer-events: none;
  }
  .text input {
    width: 100%;
    height: var(--control-h-sm);
    padding: 0 28px;
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-sm);
  }
  .text input:focus-visible {
    outline: 2px solid var(--focus);
    border-color: var(--focus);
  }
  .text kbd {
    position: absolute;
    right: 6px;
    padding: 0 5px;
    border: 1px solid var(--border);
    border-radius: 3px;
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .text input:focus ~ kbd,
  .text input:not(:placeholder-shown) ~ kbd {
    display: none;
  }
  .chips {
    display: contents;
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .chip {
    display: inline-flex;
    align-items: center;
    height: var(--control-h-sm);
    max-width: 320px;
    border: 1px solid var(--control-border);
    border-radius: var(--radius-pill);
    background: var(--surface-muted);
    font: var(--text-sm);
  }
  .chip .body {
    display: inline-flex;
    gap: 6px;
    min-width: 0;
    padding: 0 var(--space-1) 0 var(--space-3);
    height: 100%;
    border: 0;
    background: transparent;
    color: var(--text);
    font: inherit;
    cursor: pointer;
  }
  .chip .k {
    color: var(--text-muted);
    align-self: center;
  }
  .chip .v {
    align-self: center;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-weight: 500;
  }
  .chip .x {
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    margin-right: 2px;
    border: 0;
    border-radius: 50%;
    background: transparent;
    color: var(--text-muted);
    cursor: pointer;
  }
  .chip .x:hover {
    background: var(--pressed);
    color: var(--text);
  }
  .chip button:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 1px;
    border-radius: var(--radius-pill);
  }
  .menu ul {
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .row {
    display: flex;
    align-items: center;
    justify-content: space-between;
    width: 100%;
    height: 30px;
    padding: 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text);
    font: var(--text-md);
    text-align: left;
    cursor: pointer;
  }
  .row:hover,
  .row:focus-visible {
    background: var(--hover);
  }
  .row.on {
    background: var(--surface-selected);
    font-weight: 600;
  }
  .back {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    width: 100%;
    height: 28px;
    padding: 0 var(--space-2);
    border: 0;
    border-bottom: 1px solid var(--border);
    background: transparent;
    color: var(--text-muted);
    font: var(--text-sm);
    font-weight: 600;
    cursor: pointer;
  }
  .options {
    padding-top: var(--space-1);
  }
  .options li {
    padding: 3px var(--space-2);
  }
  .none {
    padding: var(--space-2);
    color: var(--text-muted);
    font: var(--text-sm);
  }
</style>
