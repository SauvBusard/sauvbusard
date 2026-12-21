<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import ImagesIcon from '@lucide/svelte/icons/images';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import XIcon from '@lucide/svelte/icons/x';
  import { router } from '../../app/router.svelte';
  import { api, ApiError } from '../../lib/api';
  import { MEDIA_CHANGED, trashMedia } from '../../lib/media/trash';
  import { openLightbox } from '../../lib/media/lightbox.svelte';
  import { formatDuration } from '../../lib/media/lightboxState';
  import MediaThumb from '../../lib/media/MediaThumb.svelte';
  import { mediaId, toLightboxItem, type MediaItem, type MediaPage } from '../../lib/media/types';
  import { isAdmin, session } from '../../lib/session/index.svelte';
  import { getParam, setParams } from '../../lib/url';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatInt, formatLongDate } from '../../lib/ui/format';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import Switch from '../../lib/ui/Switch.svelte';
  import Tooltip from '../../lib/ui/Tooltip.svelte';
  import { loadFullReference, toOptions, type FullReference } from '../entry/refdata';
  import { countLabel, EMPTY_FILTERS, filtersFromSearch, filtersToParams, filtersToQuery, groupByDay, isFiltered, isSelectable, mergePage, toggleSelected, type Filters } from './logic';
  import { registerMedia } from './registry';
  import { TID } from './testids';

  const filters = $derived(filtersFromSearch(router.search));
  const meId = $derived(session.me?.id ?? null);

  let items = $state<MediaItem[]>([]);
  let cursor = $state<string | null>(null);
  let loading = $state(true);
  let loadingMore = $state(false);
  let error = $state<ApiError | Error | null>(null);
  let ref = $state<FullReference | null>(null);
  let selected = $state<Set<string>>(new Set());
  let focusId = $state<string | null>(null);
  let sentinel = $state<HTMLElement>();
  let busy = $state(false);
  let generation = 0;
  let closeLightbox: (() => void) | null = null;

  const groups = $derived(groupByDay(items));
  const filtered = $derived(isFiltered(filters));
  const selectedCount = $derived(selected.size);
  const speciesOptions = $derived([{ value: '', label: 'Toutes les espèces' }, ...(ref ? ref.species.map((s) => ({ value: s.code, label: s.label_fr })) : [])]);
  const typeOptions = [
    { value: '', label: 'Photos et vidéos' },
    { value: 'photo', label: 'Photos' },
    { value: 'video', label: 'Vidéos' },
  ];

  function setFilters(next: Partial<Filters>) {
    setParams(filtersToParams({ ...filters, ...next }), 'replace');
  }

  async function load(reset: boolean, signal?: { stale: () => boolean }) {
    const mine = ++generation;
    if (reset) {
      loading = true;
      error = null;
    } else loadingMore = true;
    try {
      const page = await api<MediaPage>('/media', { query: filtersToQuery(filters, reset ? null : cursor) });
      if (mine !== generation) return;
      registerMedia(page.items);
      items = reset ? page.items : mergePage(items, page.items);
      cursor = page.next_cursor;
      if (reset) {
        selected = new Set();
        focusId = null;
      }
      error = null;
      void signal;
    } catch (e) {
      if (mine !== generation) return;
      error = e as Error;
    } finally {
      if (mine === generation) {
        loading = false;
        loadingMore = false;
      }
    }
  }

  const filterKey = $derived(JSON.stringify(filters));

  $effect(() => {
    void filterKey;
    untrack(() => void load(true));
  });

  onMount(() => {
    void loadFullReference().then((r) => (ref = r), () => {});
    const reload = () => void load(true);
    window.addEventListener(MEDIA_CHANGED, reload);
    return () => {
      window.removeEventListener(MEDIA_CHANGED, reload);
      closeLightbox?.();
    };
  });

  $effect(() => {
    if (!sentinel) return;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (entry?.isIntersecting && cursor && !loading && !loadingMore && !error) void load(false);
      },
      { rootMargin: '400px' },
    );
    observer.observe(sentinel);
    return () => observer.disconnect();
  });

  const mediaParam = $derived(new URLSearchParams(router.search).get('media'));

  $effect(() => {
    const id = mediaParam;
    const list = items;
    untrack(() => {
      if (!id) {
        closeLightbox?.();
        return;
      }
      if (closeLightbox) return;
      const index = list.findIndex((i) => mediaId(i) === id);
      if (index >= 0) show(index, null, false);
      else if (cursor && !loading && !loadingMore) void load(false);
      else if (!loading && !loadingMore && !cursor) setParams({ media: null }, 'replace');
    });
  });

  function show(index: number, origin: HTMLElement | null, push: boolean) {
    const id = mediaId(items[index]!);
    if (push) setParams({ media: id });
    const snapshot = items.map((i) => toLightboxItem(i, meId));
    closeLightbox = openLightbox(snapshot, index, {
      origin,
      onchange: (item) => {
        if (getParam('media') !== item.id) setParams({ media: item.id }, 'replace');
        focusId = item.id;
      },
      onremoved: (id) => {
        items = items.filter((i) => mediaId(i) !== id);
      },
      onclose: () => {
        closeLightbox = null;
        if (getParam('media')) setParams({ media: null }, 'replace');
      },
    });
  }

  function open(item: MediaItem, event: MouseEvent | KeyboardEvent) {
    const index = items.findIndex((i) => mediaId(i) === mediaId(item));
    show(index, event.currentTarget as HTMLElement, true);
  }

  function toggle(id: string) {
    selected = toggleSelected(selected, id);
  }

  async function trashSelected() {
    if (!selectedCount || busy) return;
    busy = true;
    const targets = items.filter((i) => selected.has(mediaId(i))).map((i) => ({ kind: i.kind, id: mediaId(i) }));
    try {
      await trashMedia(targets);
    } finally {
      busy = false;
    }
  }

  function clearAll() {
    setParams(filtersToParams(EMPTY_FILTERS), 'replace');
  }

  function onkeydown(event: KeyboardEvent) {
    const target = event.target as HTMLElement;
    const button = target.closest<HTMLElement>('[data-media-id]');
    if (!button) return;
    const id = button.dataset.mediaId!;
    if (event.key === 'x' && !event.ctrlKey && !event.metaKey) {
      const item = items.find((i) => mediaId(i) === id);
      if (item && isSelectable(item, meId)) {
        event.preventDefault();
        toggle(id);
      }
      return;
    }
    const keys = ['ArrowRight', 'ArrowLeft', 'ArrowDown', 'ArrowUp', 'Home', 'End'];
    if (!keys.includes(event.key)) return;
    event.preventDefault();
    const all = [...(grid?.querySelectorAll<HTMLElement>('[data-media-id]') ?? [])];
    const i = all.indexOf(button);
    let next: HTMLElement | undefined;
    if (event.key === 'ArrowRight') next = all[i + 1];
    else if (event.key === 'ArrowLeft') next = all[i - 1];
    else if (event.key === 'Home') next = all[0];
    else if (event.key === 'End') next = all[all.length - 1];
    else {
      const rect = button.getBoundingClientRect();
      const down = event.key === 'ArrowDown';
      const candidates = all.filter((el) => {
        const r = el.getBoundingClientRect();
        return down ? r.top > rect.bottom - 4 : r.bottom < rect.top + 4;
      });
      candidates.sort((a, b) => {
        const ra = a.getBoundingClientRect();
        const rb = b.getBoundingClientRect();
        const va = Math.abs(ra.top - rect.top) * 1000 + Math.abs(ra.left - rect.left);
        const vb = Math.abs(rb.top - rect.top) * 1000 + Math.abs(rb.left - rect.left);
        return va - vb;
      });
      next = candidates[0];
    }
    if (next) {
      focusId = next.dataset.mediaId!;
      next.focus();
      next.scrollIntoView({ block: 'nearest' });
    }
  }

  let grid = $state<HTMLElement>();
  const tabStop = $derived(focusId && items.some((i) => mediaId(i) === focusId) ? focusId : items[0] ? mediaId(items[0]) : null);
  const status = $derived(loading ? 'Chargement…' : error ? '' : countLabel(items.length, !!cursor));
</script>

<section class="library" data-testid={TID.screen}>
  <div class="bar" role="search" aria-label="Filtres de la photothèque">
    <h1 tabindex="-1">Photothèque</h1>
    <div class="fields">
      <Select label="Espèce" value={filters.species[0] ?? ''} options={speciesOptions} onchange={(e) => setFilters({ species: e.currentTarget.value ? [e.currentTarget.value] : [] })} testid={TID.filter.species} />
      <Select label="Type" value={filters.type} options={typeOptions} onchange={(e) => setFilters({ type: e.currentTarget.value as Filters['type'] })} testid={TID.filter.type} />
      <DateField label="Du" value={filters.from} onchange={(e) => setFilters({ from: e.currentTarget.value })} testid={TID.filter.from} />
      <DateField label="Au" value={filters.to} onchange={(e) => setFilters({ to: e.currentTarget.value })} testid={TID.filter.to} />
      <div class="switch"><Switch label="Mes médias" checked={filters.mine} onclick={() => setFilters({ mine: !filters.mine })} testid={TID.filter.mine} /></div>
      {#if filtered}<Button variant="quiet" size="sm" onclick={clearAll} testid={TID.filter.clear}>Effacer les filtres</Button>{/if}
    </div>
    <p class="count" aria-live="polite" data-testid={TID.count}>{status}</p>
  </div>

  {#if selectedCount}
    <div class="selection" role="region" aria-label="Sélection">
      <strong>{formatInt(selectedCount)} {selectedCount > 1 ? 'sélectionnés' : 'sélectionné'}</strong>
      <Button variant="danger" size="sm" icon={Trash2Icon} loading={busy} onclick={trashSelected} testid={TID.trash}>Mettre à la corbeille</Button>
      <Button variant="quiet" size="sm" icon={XIcon} onclick={() => (selected = new Set())}>Effacer la sélection</Button>
    </div>
  {/if}

  {#if error && items.length}
    <Banner tone="error" testid="library.error">
      Connexion impossible au serveur.
      {#snippet action()}<Button size="sm" onclick={() => void load(true)}>Réessayer</Button>{/snippet}
    </Banner>
  {/if}

  {#if loading && !items.length}
    <div class="skeletons" data-testid="library.loading">
      <Skeleton variant="line" width="220px" label="Chargement de la photothèque" />
      <div class="cells">
        {#each Array.from({ length: 18 }) as _, i (i)}<Skeleton variant="block" height="168px" label="" />{/each}
      </div>
    </div>
  {:else if error && !items.length}
    <ErrorState title="Photothèque indisponible" message={error instanceof ApiError && error.status ? 'Le serveur a répondu par une erreur.' : 'Connexion impossible au serveur.'} code={error instanceof ApiError ? error.code : undefined} onretry={() => void load(true)} testid="library.error_state" />
  {:else if !items.length}
    {#if filtered}
      <EmptyState icon={ImagesIcon} title="Aucun résultat pour ces filtres." text="Élargissez la période ou changez d’espèce." testid={TID.empty}>
        {#snippet action()}<Button onclick={clearAll}>Effacer les filtres</Button>{/snippet}
      </EmptyState>
    {:else}
      <EmptyState icon={ImagesIcon} title="Aucun média pour l’instant." text="Les photos et vidéos ajoutées aux observations et aux nids apparaissent ici." testid={TID.empty}>
        {#snippet action()}<Button variant="primary" href="/observations/nouvelle">Nouvelle observation</Button>{/snippet}
      </EmptyState>
    {/if}
  {:else}
    <!-- svelte-ignore a11y_no_static_element_interactions -->
    <div class="grid" bind:this={grid} {onkeydown} data-testid={TID.grid} data-count={items.length}>
      {#each groups as group (group.date)}
        <section class="day" aria-labelledby={`day-${group.date}`}>
          <h2 id={`day-${group.date}`}>
            {formatLongDate(group.date)}
            <span class="n">{formatInt(group.items.length)}</span>
          </h2>
          <div class="cells">
            {#each group.items as item (mediaId(item))}
              {@const id = mediaId(item)}
              {@const mine = isSelectable(item, meId)}
              {@const duration = item.kind === 'video' ? formatDuration(item.video?.duration_ms) : null}
              {@const on = selected.has(id)}
              <div class="cell" class:on>
                <button
                  type="button"
                  class="open"
                  data-media-id={id}
                  tabindex={tabStop === id ? 0 : -1}
                  aria-label={`${item.kind === 'video' ? 'Vidéo' : 'Photo'} : ${item.parent_label}${item.author_pseudonym && !item.author_hidden ? `, ${item.author_pseudonym}` : ''}`}
                  onclick={(e) => open(item, e)}
                  onfocus={() => (focusId = id)}
                  data-testid={TID.item(id)}
                >
                  <MediaThumb
                    src={item.kind === 'photo' ? item.photo!.url_thumb : item.video!.url_poster_thumb}
                    alt=""
                    {duration}
                    width={item.kind === 'photo' ? item.photo!.width : item.video!.poster_width}
                    height={item.kind === 'photo' ? item.photo!.height : item.video!.poster_height}
                  />
                  <span class="caption">{item.parent_label}</span>
                </button>
                {#if mine}
                  <input type="checkbox" class="pick" checked={on} onchange={() => toggle(id)} aria-label={`Sélectionner : ${item.parent_label}`} data-testid={TID.select(id)} />
                {:else if selectedCount || false}
                  <Tooltip text="Vous ne pouvez mettre à la corbeille que vos médias." placement="top">
                    <input type="checkbox" class="pick" disabled aria-label="Sélection impossible : média d’un autre auteur" />
                  </Tooltip>
                {/if}
              </div>
            {/each}
          </div>
        </section>
      {/each}
    </div>
    <div bind:this={sentinel} class="sentinel">
      {#if loadingMore}<span class="more">Chargement…</span>{:else if !cursor}<span class="more">Fin de la photothèque</span>{/if}
    </div>
  {/if}
</section>

<style>
  .library {
    display: grid;
    gap: var(--space-4);
    align-content: start;
  }
  .bar {
    position: sticky;
    top: calc(-1 * var(--space-6));
    z-index: 3;
    display: grid;
    gap: var(--space-3);
    margin: calc(-1 * var(--space-6)) calc(-1 * var(--gutter)) 0;
    padding: var(--space-4) var(--gutter) var(--space-3);
    background: var(--canvas);
    border-bottom: 1px solid var(--border);
  }
  h1 {
    margin: 0;
    font: var(--title-md);
  }
  .fields {
    display: flex;
    flex-wrap: wrap;
    align-items: end;
    gap: var(--space-3) var(--space-4);
  }
  .fields :global(select),
  .fields :global(input[type='text']) {
    min-width: 150px;
  }
  .switch {
    display: flex;
    align-items: center;
    height: var(--control-h);
  }
  .count {
    margin: 0;
    font: var(--text-sm);
    color: var(--text-muted);
    min-height: 1.125rem;
  }
  .selection {
    position: sticky;
    top: 84px;
    z-index: 3;
    display: flex;
    align-items: center;
    gap: var(--space-3);
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-selected);
    box-shadow: var(--shadow-2);
  }
  .selection strong {
    font: var(--title-sm);
    margin-inline-end: auto;
  }
  .grid {
    display: grid;
    gap: var(--space-6);
  }
  .day h2 {
    position: sticky;
    top: 84px;
    z-index: 2;
    display: flex;
    align-items: baseline;
    gap: var(--space-2);
    margin: 0 0 var(--space-2);
    padding: var(--space-1) 0;
    font: var(--title-sm);
    background: var(--canvas);
  }
  .n {
    font: var(--text-sm);
    font-weight: 400;
    color: var(--text-muted);
    font-variant-numeric: tabular-nums;
  }
  .cells {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(168px, 1fr));
    gap: var(--space-3);
  }
  .cell {
    position: relative;
    min-width: 0;
  }
  .open {
    display: grid;
    gap: var(--space-1);
    width: 100%;
    padding: 0;
    border: 0;
    background: none;
    color: inherit;
    text-align: start;
    cursor: pointer;
  }
  .open :global(.thumb) {
    aspect-ratio: 4 / 3 !important;
    border-radius: var(--radius-control);
    border: 1px solid var(--border);
  }
  .open :global(img) {
    object-fit: cover;
  }
  .open:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
    border-radius: var(--radius-control);
  }
  .open:hover :global(.thumb) {
    border-color: var(--control-border);
  }
  .on .open :global(.thumb) {
    outline: 3px solid var(--primary);
    outline-offset: -3px;
  }
  .caption {
    font: var(--text-sm);
    color: var(--text-muted);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .pick {
    position: absolute;
    inset-block-start: var(--space-2);
    inset-inline-start: var(--space-2);
    width: 18px;
    height: 18px;
    margin: 0;
    accent-color: var(--primary-fill);
    opacity: 0;
    cursor: pointer;
  }
  .pick:disabled {
    cursor: not-allowed;
  }
  .cell:hover .pick,
  .cell:focus-within .pick,
  .cell.on .pick {
    opacity: 1;
  }
  .skeletons {
    display: grid;
    gap: var(--space-4);
  }
  .sentinel {
    min-height: 40px;
    display: grid;
    place-items: center;
  }
  .more {
    font: var(--text-sm);
    color: var(--text-muted);
  }
</style>
