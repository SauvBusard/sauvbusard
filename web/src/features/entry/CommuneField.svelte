<script lang="ts">
  import Field from '../../lib/ui/Field.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { communeLabel, searchInTerritory, type Commune, type Gazetteer } from './places';

  let {
    gazetteer,
    insee,
    fallback = null,
    auto = false,
    error,
    onpick,
    testid,
    manualTestid,
  }: {
    gazetteer: Gazetteer | null;
    insee: string;
    fallback?: Commune | null;
    auto?: boolean;
    error?: string | null;
    onpick: (insee: string) => void;
    testid: string;
    manualTestid: string;
  } = $props();

  const id = $props.id();
  const listId = `${id}-list`;
  const code = $derived(insee.trim().toUpperCase());
  const commune = $derived(gazetteer?.byInsee(code) ?? (fallback?.insee === code ? fallback : null));
  const detail = $derived([commune?.departement.name ? `${commune.departement.name} · ${commune.region.name}` : '', `INSEE ${code}`].filter(Boolean).join(' · '));
  const label = $derived(commune ? communeLabel(commune) : code ? `Commune ${code}` : '');

  let text = $state('');
  let open = $state(false);
  let active = $state(0);
  let manual = $state(false);
  let manualValue = $state('');

  $effect(() => {
    if (!open) text = label;
  });
  $effect(() => {
    manualValue = insee;
  });

  const hits = $derived(open && gazetteer ? searchInTerritory(gazetteer, text, 8) : []);
  const twins = $derived(new Set(hits.map((c) => c.name).filter((n, i, all) => all.indexOf(n) !== i)));

  function choose(c: Commune) {
    open = false;
    text = communeLabel(c);
    onpick(c.insee);
  }

  function oninput(event: Event & { currentTarget: HTMLInputElement }) {
    text = event.currentTarget.value;
    open = true;
    active = 0;
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.key === 'ArrowDown' && open) {
      event.preventDefault();
      active = Math.min(active + 1, hits.length - 1);
    } else if (event.key === 'ArrowUp' && open) {
      event.preventDefault();
      active = Math.max(active - 1, 0);
    } else if (event.key === 'Enter' && open && hits[active]) {
      event.preventDefault();
      choose(hits[active]!);
    } else if (event.key === 'Escape' && open) {
      event.preventDefault();
      event.stopPropagation();
      open = false;
    }
  }

  function onblur() {
    const cleared = !text.trim() && code !== '';
    open = false;
    if (cleared) onpick('');
    text = cleared ? '' : label;
  }
</script>

<div class="commune">
  <Field {id} label="Commune" {error} help="Nom ou code postal : choisissez dans la liste." {testid}>
    {#snippet children({ describedby, invalid })}
      <div class="control">
        <input
          {id}
          type="text"
          role="combobox"
          autocomplete="off"
          spellcheck="false"
          aria-expanded={open && hits.length > 0}
          aria-controls={open && hits.length ? listId : undefined}
          aria-autocomplete="list"
          aria-activedescendant={open && hits.length ? `${id}-opt-${active}` : undefined}
          aria-describedby={describedby}
          aria-invalid={invalid || undefined}
          placeholder="ex. Toul ou 54200"
          value={text}
          data-testid={testid}
          {oninput}
          {onkeydown}
          {onblur}
          onfocus={(e) => e.currentTarget.select()}
        />
        {#if open && text.trim()}
          {#if hits.length}
            <ul id={listId} class="popup" role="listbox" aria-label="Communes">
              {#each hits as c, i (c.insee)}
                <li
                  id="{id}-opt-{i}"
                  role="option"
                  aria-selected={c.insee === code}
                  class={{ active: i === active }}
                  data-testid={`${testid}.option.${c.insee}`}
                  onmousedown={(e) => {
                    e.preventDefault();
                    choose(c);
                  }}
                  onmousemove={() => (active = i)}
                >
                  <span>{communeLabel(c)}</span>
                  {#if twins.has(c.name) || !c.core}<span class="hint">{c.departement.name}</span>{/if}
                </li>
              {/each}
            </ul>
          {:else}
            <div class="popup empty" role="status">{gazetteer ? 'Aucune commune trouvée' : 'Liste des communes indisponible'}</div>
          {/if}
        {/if}
      </div>
    {/snippet}
  </Field>
  {#if code}
    <p class="muted" data-testid={`${testid}.detail`}>
      {detail}
    </p>
  {/if}
  {#if auto}<p class="muted" data-testid={`${testid}.auto`}>Rempli depuis la position</p>{/if}
  <button type="button" class="link" aria-expanded={manual} data-testid={`${testid}.manual`} onclick={() => (manual = !manual)}>Saisir un code INSEE</button>
  {#if manual}
    <TextField label="Code INSEE" bind:value={manualValue} maxlength={5} help="Pour une commune absente de la liste." testid={manualTestid} onchange={() => onpick(manualValue.trim().toUpperCase())} />
  {/if}
</div>

<style>
  .commune {
    display: grid;
    gap: var(--space-1);
  }
  .control {
    position: relative;
  }
  input {
    width: 100%;
    height: var(--control-h);
    padding: 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
  }
  input:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
    border-color: var(--focus);
  }
  input[aria-invalid='true'] {
    border-color: var(--danger);
  }
  .popup {
    position: absolute;
    z-index: 20;
    top: calc(var(--control-h) + 2px);
    left: 0;
    right: 0;
    max-height: 260px;
    margin: 0;
    padding: var(--space-1) 0;
    overflow-y: auto;
    list-style: none;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
  }
  li {
    display: flex;
    justify-content: space-between;
    gap: var(--space-2);
    padding: 5px var(--space-2);
    font: var(--text-md);
    cursor: pointer;
  }
  li.active {
    background: var(--hover);
  }
  .hint {
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .empty {
    padding: var(--space-2);
    color: var(--text-muted);
    font: var(--text-md);
  }
  .muted {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .link {
    justify-self: start;
    padding: 0;
    border: 0;
    background: none;
    color: var(--text-muted);
    font: var(--text-xs);
    text-decoration: underline;
    cursor: pointer;
  }
  .link:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
</style>
