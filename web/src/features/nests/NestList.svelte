<script lang="ts">
  import DownloadIcon from '@lucide/svelte/icons/download';
  import { untrack } from 'svelte';
  import { openPanel, panel } from '../../app/panel';
  import { href, navigate } from '../../app/router.svelte';
  import { TID as WS } from '../workspace/testids';
  import { exportDisabledReason, exportFileName } from '../../lib/export/filename';
  import { downloadText } from '../../lib/export/download';
  import { session } from '../../lib/session/index.svelte';
  import { viewerOf } from '../../lib/table/access';
  import ActionBar from '../../lib/table/ActionBar.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import FilterBar from '../../lib/table/FilterBar.svelte';
  import { activeFilterCount, clearFilterParams, exportFilterParts } from '../../lib/table/filters';
  import { currentParams, param } from '../../lib/table/urlstate.svelte';
  import { createListController } from '../../lib/table/list.svelte';
  import { pruneSelection, selectionWithKind } from '../../lib/table/listState';
  import { toCsv } from '../../lib/table/model';
  import { fullReference, loadFullReference } from '../../lib/table/reference.svelte';
  import SavedViewMenu from '../../lib/table/SavedViewMenu.svelte';
  import { createTablePrefs } from '../../lib/table/tableprefs.svelte';
  import { GRID } from '../../lib/table/testids';
  import { setParams } from '../../lib/url';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import { isTypingTarget } from '../../lib/ui/keys';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import StatusPill from '../../lib/ui/StatusPill.svelte';
  import { clearSelection, selection, setHover, setSelection } from '../workspace/selection';
  import { nestColumns } from './columns';
  import { createInlineEditor } from './inline.svelte';
  import { normalizeNest } from './normalize';
  import type { NestRow } from './types';

  let {
    extra,
    clientFilter,
    embedded = false,
    actions = true,
    emptyTestid,
    onrows,
  }: {
    extra?: () => Record<string, string | number | boolean | null | undefined>;
    clientFilter?: (row: NestRow) => boolean;
    embedded?: boolean;
    actions?: boolean;
    emptyTestid?: string;
    onrows?: (rows: NestRow[]) => void;
  } = $props();

  const viewer = $derived(viewerOf(session.me));
  const columns = nestColumns(() => viewer);
  const prefs = createTablePrefs('nests', columns);
  const list = createListController<NestRow>({
    kind: 'nests',
    columns,
    rowId: (r) => r.id,
    normalize: normalizeNest,
    extra: () => extra?.() ?? {},
    clientFilter: (r) => !clientFilter || clientFilter(r),
    visibleKeys: () => prefs.visible,
  });

  let activeId = $state<string | null>(null);
  let grid = $state<ReturnType<typeof DataTable<NestRow>>>();
  let actionBar = $state<{ requestTrash: () => void }>();

  const editor = createInlineEditor<NestRow>({
    type: 'nest',
    optimistic: (row, changes) => list.patch(row.id, changes as Partial<NestRow>),
    apply: (row, record) => {
      const patch: Partial<NestRow> = {};
      if (typeof record.updated_at === 'string') patch.updated_at = record.updated_at;
      for (const key of Object.keys(record)) if (key in row && key !== 'id') (patch as Record<string, unknown>)[key] = record[key];
      list.patch(row.id, patch);
    },
  });

  const selectedIds = $derived(selection.ids.filter((k) => k.startsWith('n:')).map((k) => k.slice(2)));
  const selectedRows = $derived(selectedIds.map((id) => list.byId(id)).filter((r): r is NestRow => !!r));

  $effect(() => {
    void loadFullReference();
    void fullReference.value;
  });

  $effect(() => {
    const rows = list.rows;
    untrack(() => onrows?.(rows));
  });

  function onselect(ids: string[]) {
    setSelection(selectionWithKind(selection.ids, 'n:', ids));
  }

  $effect(() => {
    const present = list.loadedIds;
    untrack(() => {
      const next = pruneSelection(selection.ids, 'n:', present);
      if (next !== selection.ids) setSelection(next);
    });
  });

  function onopen(req: { id: string; full: boolean }) {
    activeId = req.id;
    if (req.full) navigate(`/nids/${req.id}`);
    else {
      openPanel({ kind: 'nest', id: req.id });
    }
  }

  export function exportCsv(): void {
    const rows = selectedRows.length ? selectedRows : list.rows;
    if (!rows.length) return;
    downloadText(toCsv(rows, columns, (r) => r.id, prefs.visible), exportFileName('nids', exportFilterParts('nests', currentParams(), selectedRows.length), 'csv'));
  }

  function step(delta: number) {
    const rows = list.rows;
    const current = panel.target?.kind === 'nest' ? rows.findIndex((r) => r.id === panel.target?.id) : -1;
    const next = rows[current + delta];
    if (!next) return;
    activeId = next.id;
    openPanel({ kind: 'nest', id: next.id });
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey || isTypingTarget(event.target)) return;
    if (panel.target?.kind === 'nest' && (event.key === ',' || event.key === '.')) {
      event.preventDefault();
      step(event.key === '.' ? 1 : -1);
    } else if (event.key === 'Delete' && selectedRows.length && event.target instanceof HTMLElement && event.target.closest('[role="grid"]')) {
      event.preventDefault();
      actionBar?.requestTrash();
    }
  }

  export function reveal(id: string): void {
    activeId = id;
    grid?.scrollToId(id);
  }

  export function focusRow(id: string): void {
    activeId = id;
    grid?.focusRow(id);
  }

  export function active(): string | null {
    return activeId;
  }

  const filtered = $derived(activeFilterCount('nests', currentParams()) > 0 || !!param('q'));

  function clearFilters() {
    setParams({ ...clearFilterParams('nests'), q: null }, 'push');
  }

  const errorText = $derived(list.error ? 'Les nids n’ont pas pu être chargés.' : null);

  let panelWasOpen = false;
  $effect(() => {
    const open = panel.target?.kind === 'nest';
    if (panelWasOpen && !panel.target && activeId) {
      const id = activeId;
      setTimeout(() => grid?.focusRow(id), 60);
    }
    panelWasOpen = open;
  });
</script>

<svelte:window {onkeydown} />

<div class={['list', { embedded }]}>
  {#if !embedded}
    <div class="head">
      <SavedViewMenu kind="nests" />
      <FilterBar kind="nests" count={list.loading && !list.rows.length ? null : list.total} noun={['nid', 'nids']} loading={list.loading} />
    </div>
  {/if}
  {#if actions && selectedRows.length}
    <ActionBar bind:this={actionBar} kind="nests" rows={selectedRows.map((r) => ({ ...r }))} onexport={exportCsv} onclear={clearSelection} onchanged={() => void list.refresh()} />
  {/if}
  <div class="grid">
    <DataTable
      bind:this={grid}
      rows={list.rows}
      {columns}
      visible={prefs.visible}
      rowId={(r) => r.id}
      total={list.total}
      sort={prefs.sort}
      onsort={(next) => prefs.setSort(next)}
      selectable
      selected={selectedIds}
      {onselect}
      bind:activeId
      {onopen}
      onhover={(id) => setHover(id ? `n:${id}` : null)}
      oncommit={(c) => editor.commit(c)}
      hoverId={selection.hoverId?.startsWith('n:') ? selection.hoverId.slice(2) : null}
      onresize={(key, width) => prefs.setWidth(key, width)}
      widths={prefs.widths}
      density={prefs.density}
      loading={list.loading}
      error={errorText}
      onretry={() => void list.refresh()}
      hasMore={list.hasMore}
      onloadmore={() => list.loadMore()}
      label="Nids"
      noun={['nid', 'nids']}
      defaultVisible={prefs.defaults}
      onvisible={(next) => prefs.setVisible(next)}
      ondensity={(d) => prefs.setDensity(d)}
      hideCount={embedded}
      rowLabel={(r) => r.national_code ?? 'Nid sans code'}
    >
      {#snippet cell(row, col)}
        {#if col.key === 'species'}
          <SpeciesDot code={row.species} />
        {:else if col.key === 'status'}
          <StatusPill code={row.status} species={row.species} />
        {/if}
      {/snippet}
      {#snippet empty()}
        {#if filtered}
          <EmptyState inset testid={emptyTestid} title="Aucun nid ne correspond aux filtres" text="Modifiez ou effacez les filtres pour élargir la liste.">
            {#snippet action()}<Button size="sm" onclick={clearFilters}>Effacer les filtres</Button>{/snippet}
          </EmptyState>
        {:else}
          <EmptyState inset testid={emptyTestid} title="Aucun nid" text="Les nids enregistrés apparaîtront ici.">
            {#snippet action()}<Button variant="primary" size="sm" href={href('/nids/nouveau')} testid={WS.emptyCreate}>Nouveau nid</Button>{/snippet}
          </EmptyState>
        {/if}
      {/snippet}
      {#snippet toolbarEnd()}
        <Button size="sm" variant="quiet" icon={DownloadIcon} disabled={!list.rows.length} title={exportDisabledReason(list.rows.length, list.loading) ?? undefined} onclick={exportCsv} testid={GRID.exportCsv}>Exporter CSV</Button>
      {/snippet}
    </DataTable>
  </div>
</div>


<style>
  .list {
    display: flex;
    flex-direction: column;
    min-height: 0;
    height: 100%;
    background: var(--surface);
  }
  .list:not(.embedded) {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
  }
  .grid :global(.toolbar) {
    border-radius: 0 0 var(--radius-card) var(--radius-card);
  }
  .head {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    background: var(--surface-muted);
    border-bottom: 1px solid var(--border);
    border-radius: var(--radius-card) var(--radius-card) 0 0;
  }
  .grid {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
  }
  .grid :global(.table) {
    border: 0;
    border-radius: 0;
  }
</style>
