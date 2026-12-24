<script lang="ts">
  import { parisDay } from '../export/filename';
  import { setParams } from '../url';
  import DateField from '../ui/DateField.svelte';
  import Select from '../ui/Select.svelte';
  import TextField from '../ui/TextField.svelte';
  import { filterParamChanges, splitList, type FilterDef, type FilterOption } from './filters';
  import { FILTERS } from './testids';

  let { def, value, onclose }: { def: FilterDef; value: string; onclose: () => void } = $props();

  let search = $state('');
  let loaded = $state<FilterOption[] | null>(null);
  let failed = $state(false);
  let draft = $state('');
  let from = $state('');
  let to = $state('');

  $effect(() => {
    draft = value;
    [from, to] = value.split('|').length === 2 ? (value.split('|') as [string, string]) : ['', ''];
  });

  $effect(() => {
    if (!def.load || loaded) return;
    def.load().then(
      (o) => (loaded = o),
      () => (failed = true),
    );
  });

  const options = $derived(loaded ?? def.options?.() ?? []);
  const shown = $derived(
    search ? options.filter((o) => o.label.toLowerCase().includes(search.toLowerCase()) || o.value.toLowerCase().includes(search.toLowerCase())) : options,
  );
  const selected = $derived(def.kind === 'multi' ? splitList(value) : []);
  const years = $derived(Array.from({ length: new Date().getFullYear() - 2018 }, (_, i) => String(new Date().getFullYear() + 1 - i)));
  const listTestid = $derived(def.key === 'departement' ? FILTERS.departement : def.key === 'region' ? FILTERS.region : undefined);

  function apply(next: string | null) {
    setParams(filterParamChanges(def, next), 'push');
  }

  function toggle(code: string) {
    const next = selected.includes(code) ? selected.filter((c) => c !== code) : [...selected, code];
    apply(next.length ? next.join(',') : null);
  }

  function applyDates(f: string, t: string) {
    from = f;
    to = t;
    apply(f || t ? `${f}|${t}` : null);
  }

  function quick(kind: '30' | 'season' | 'year') {
    const today = new Date();
    const iso = parisDay;
    const y = Number(parisDay(today).slice(0, 4));
    if (kind === '30') applyDates(iso(new Date(today.getTime() - 30 * 86_400_000)), iso(today));
    else if (kind === 'season') applyDates(`${y}-03-01`, `${y}-09-30`);
    else applyDates(`${y}-01-01`, `${y}-12-31`);
  }
</script>

<div class="editor">
  {#if def.kind === 'multi'}
    {#if options.length > 8}
      <input class="search" type="search" placeholder="Rechercher" aria-label="Rechercher dans {def.label}" bind:value={search} />
    {/if}
    <ul class="list" data-testid={listTestid}>
      {#each shown as option (option.value)}
        <li>
          <label class="opt">
            <input type="checkbox" checked={selected.includes(option.value)} onchange={() => toggle(option.value)} data-testid={FILTERS.option(option.value)} />
            <span>{option.label}</span>
          </label>
        </li>
      {:else}
        <li class="none">Aucun choix</li>
      {/each}
    </ul>
  {:else if def.kind === 'select'}
    <ul class="list" data-testid={listTestid}>
      {#each shown as option (option.value)}
        <li>
          <button
            type="button"
            class={['pick', { on: value === option.value }]}
            aria-pressed={value === option.value}
            data-testid={FILTERS.option(option.value)}
            onclick={() => {
              apply(value === option.value ? null : option.value);
              onclose();
            }}>{option.label}</button
          >
        </li>
      {:else}
        <li class="none">{failed ? 'Chargement impossible' : def.load && !loaded ? 'Chargement…' : 'Aucun choix'}</li>
      {/each}
    </ul>
  {:else if def.kind === 'year'}
    <Select
      label="Saison"
      hideLabel
      {value}
      placeholder="Toutes"
      options={years.map((y) => ({ value: y, label: y }))}
      testid={FILTERS.year}
      onchange={(e) => apply((e.currentTarget as HTMLSelectElement).value || null)}
    />
  {:else if def.kind === 'dates'}
    <div class="dates">
      <DateField label="Du" value={from} onchange={(e) => applyDates((e.currentTarget as HTMLInputElement).value, to)} testid="filters.date_from" />
      <DateField label="Au" value={to} onchange={(e) => applyDates(from, (e.currentTarget as HTMLInputElement).value)} testid="filters.date_to" />
      <div class="quick">
        <button type="button" class="pick" onclick={() => quick('30')}>30 jours</button>
        <button type="button" class="pick" onclick={() => quick('season')}>Saison</button>
        <button type="button" class="pick" onclick={() => quick('year')}>Année</button>
      </div>
    </div>
  {:else if def.kind === 'text'}
    <form
      onsubmit={(e) => {
        e.preventDefault();
        apply(draft.trim() || null);
        onclose();
      }}
    >
      <TextField label={def.label} bind:value={draft} mono testid="filters.text_value" />
    </form>
  {/if}
</div>

<style>
  .editor {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-2);
    min-width: 220px;
  }
  .search {
    height: 28px;
    padding: 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-sm);
  }
  .list {
    list-style: none;
    margin: 0;
    padding: 0;
    max-height: 260px;
    overflow: auto;
  }
  .opt,
  .pick {
    display: flex;
    gap: var(--space-2);
    align-items: center;
    width: 100%;
    min-height: 28px;
    padding: 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text);
    font: var(--text-sm);
    text-align: left;
    cursor: pointer;
  }
  .opt:hover,
  .pick:hover {
    background: var(--surface-muted);
  }
  .pick.on {
    background: var(--surface-selected);
    font-weight: 600;
  }
  .none {
    padding: var(--space-2);
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .dates {
    display: grid;
    gap: var(--space-2);
  }
  .quick {
    display: flex;
    gap: var(--space-1);
  }
  .quick .pick {
    border: 1px solid var(--border);
    justify-content: center;
  }
</style>
