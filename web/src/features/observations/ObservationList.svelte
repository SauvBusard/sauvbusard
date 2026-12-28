<script lang="ts">
  import { untrack } from 'svelte';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import { closePanel, openPanel, panel } from '../../app/panel';
  import { href, navigate } from '../../app/router.svelte';
  import { TID as WS } from '../workspace/testids';
  import { inverseOf, mutate, type BatchOperation } from '../../lib/data';
  import { problemMessage, session } from '../../lib/session/index.svelte';
  import ActionBar from '../../lib/table/ActionBar.svelte';
  import { conflictFormat, conflictLabels } from '../../lib/table/conflict';
  import DataTable from '../../lib/table/DataTable.svelte';
  import FilterBar from '../../lib/table/FilterBar.svelte';
  import { createListController } from '../../lib/table/list.svelte';
  import { pruneSelection, selectionWithKind } from '../../lib/table/listState';
  import { toCsv } from '../../lib/table/model';
  import { fullReference, loadFullReference } from '../../lib/table/reference.svelte';
  import SavedViewMenu from '../../lib/table/SavedViewMenu.svelte';
  import { createTablePrefs } from '../../lib/table/tableprefs.svelte';
  import { GRID } from '../../lib/table/testids';
  import type { CellCommit, ColumnDef, OpenRequest } from '../../lib/table/types';
  import { viewerOf } from '../../lib/table/access';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import { setParams } from '../../lib/url';
  import { activeFilterCount, clearFilterParams, exportFilterParts } from '../../lib/table/filters';
  import { currentParams, param } from '../../lib/table/urlstate.svelte';
  import { isTypingTarget } from '../../lib/ui/keys';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import { exportDisabledReason, exportFileName } from '../../lib/export/filename';
  import { downloadText } from '../../lib/export/download';
  import { selection, selectionKey, setHover, setSelection } from '../workspace/selection';
  import { buildObservationColumns, normalizeObservation } from './columns';
  import type { ObsRow } from './types';

  let {
    extra,
    clientFilter,
    embedded = false,
    actions = true,
    emptyTestid,
    onrows,
  }: {
    extra?: () => Record<string, string | number | boolean | null | undefined>;
    clientFilter?: (row: ObsRow) => boolean;
    embedded?: boolean;
    actions?: boolean;
    emptyTestid?: string;
    onrows?: (rows: ObsRow[]) => void;
  } = $props();

  const viewer = $derived(viewerOf(session.me));
  const columns: ColumnDef<ObsRow>[] = buildObservationColumns(() => viewer);
  const prefs = createTablePrefs('observations', columns);
  const list = createListController<ObsRow>({
    kind: 'observations',
    columns,
    rowId: (r) => r.id,
    normalize: normalizeObservation,
    extra: () => extra?.() ?? {},
    clientFilter: (r) => !clientFilter || clientFilter(r),
    visibleKeys: () => prefs.visible,
  });

  let grid = $state<ReturnType<typeof DataTable<ObsRow>>>();
  let bar = $state<ReturnType<typeof ActionBar>>();
  let activeId = $state<string | null>(null);

  $effect(() => {
    void loadFullReference();
  });

  $effect(() => {
    onrows?.(list.rows);
  });

  const selectedIds = $derived(selection.ids.filter((k) => k.startsWith('o:')).map((k) => k.slice(2)));
  const selectedRows = $derived(selectedIds.map((id) => list.byId(id)).filter((r): r is ObsRow => !!r));

  function onselect(ids: string[]) {
    setSelection(selectionWithKind(selection.ids, 'o:', ids));
  }

  $effect(() => {
    const present = list.loadedIds;
    untrack(() => {
      const next = pruneSelection(selection.ids, 'o:', present);
      if (next !== selection.ids) setSelection(next);
    });
  });

  function onopen(req: OpenRequest) {
    activeId = req.id;
    if (req.full) navigate(`/observations/${req.id}`);
    else {
      openPanel({ kind: 'observation', id: req.id });
    }
  }

  export function exportCsv(): void {
    const rows = selectedRows.length ? selectedRows : list.rows;
    if (!rows.length) return;
    downloadText(toCsv(rows, columns, (r) => r.id, prefs.visible), exportFileName('observations', exportFilterParts('observations', currentParams(), selectedRows.length), 'csv'));
  }

  function clear() {
    onselect([]);
  }

  async function commit(c: CellCommit<ObsRow>): Promise<void> {
    const column = c.column;
    const editor = column.editor!;
    const value = editor.toChange ? editor.toChange(c.raw, c.row) : c.raw;
    const operation: BatchOperation = { op: 'update', type: 'observation', id: c.row.id, if_match: c.row.updated_at, changes: { [editor.field]: value } };
    const results = await mutate([operation], {
      label: `${column.label} modifié`,
      optimistic: () => list.patch(c.row.id, { [editor.field]: value } as Partial<ObsRow>),
      undo: (res) => {
        const inverse = inverseOf(operation, c.row as unknown as Record<string, unknown>, res[0]);
        return inverse ? [inverse] : [];
      },
      labels: conflictLabels([column]),
      format: conflictFormat([column]),
    });
    const result = results[0];
    if (!result || result.status === 'applied' || result.status === 'stale') return;
    throw new Error(result.status === 'forbidden' ? 'Modification non permise' : 'Valeur refusée');
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.defaultPrevented) return;
    const typing = isTypingTarget(event.target);
    if (typing || event.ctrlKey || event.metaKey || event.altKey || document.querySelector('dialog[open]')) return;
    if (event.key === 'Delete' && selectedRows.length && (event.target as HTMLElement | null)?.closest('[role="grid"]')) {
      event.preventDefault();
      bar?.requestTrash();
      return;
    }
    if ((event.key === ',' || event.key === '.') && panel.target?.kind === 'observation') {
      const index = list.rows.findIndex((r) => r.id === panel.target?.id);
      const next = list.rows[index + (event.key === '.' ? 1 : -1)];
      if (index < 0 || !next) return;
      event.preventDefault();
      activeId = next.id;
      openPanel({ kind: 'observation', id: next.id });
      grid?.scrollToId(next.id);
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

  export function close(): void {
    closePanel();
  }

  const filtered = $derived(activeFilterCount('observations', currentParams()) > 0 || !!param('q'));

  function clearFilters() {
    setParams({ ...clearFilterParams('observations'), q: null }, 'push');
  }

  let panelWasOpen = false;
  $effect(() => {
    const open = panel.target?.kind === 'observation';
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
      <SavedViewMenu kind="observations" />
      <FilterBar kind="observations" count={list.loading && !list.rows.length ? null : list.total} noun={['observation', 'observations']} loading={list.loading} />
    </div>
  {/if}
  {#if actions && selectedRows.length}
    <ActionBar bind:this={bar} kind="observations" rows={selectedRows} onexport={exportCsv} onclear={clear} onchanged={() => void list.refresh()} />
  {/if}
  <div class="grid">
    <DataTable
      bind:this={grid}
      bind:activeId
      rows={list.rows}
      {columns}
      visible={prefs.visible}
      rowId={(r) => r.id}
      total={list.total}
      sort={prefs.sort}
      onsort={prefs.setSort}
      selectable
      selected={selectedIds}
      {onselect}
      {onopen}
      onhover={(id) => setHover(id ? selectionKey({ kind: 'observation', id }) : null)}
      oncommit={commit}
      hoverId={selection.hoverId?.startsWith('o:') ? selection.hoverId.slice(2) : null}
      widths={prefs.widths}
      onresize={prefs.setWidth}
      density={prefs.density}
      loading={list.loading}
      error={list.error ? problemMessage(list.error) : null}
      onretry={() => void list.refresh()}
      hasMore={list.hasMore}
      onloadmore={() => list.loadMore()}
      label="Observations"
      noun={['observation', 'observations']}
      defaultVisible={prefs.defaults}
      onvisible={prefs.setVisible}
      ondensity={prefs.setDensity}
      hideCount={embedded}
      rowLabel={(r) => `${r.species} ${r.observed_at}`}
    >
      {#snippet cell(row, col)}
        {#if col.key === 'species'}
          <SpeciesDot code={row.species} label={col.text(row)} />
        {:else}
          {col.text(row)}
        {/if}
      {/snippet}
      {#snippet empty()}
        {#if filtered}
          <EmptyState inset testid={emptyTestid} title="Aucune observation ne correspond aux filtres" text="Modifiez ou effacez les filtres pour élargir la liste.">
            {#snippet action()}<Button size="sm" onclick={clearFilters}>Effacer les filtres</Button>{/snippet}
          </EmptyState>
        {:else}
          <EmptyState inset testid={emptyTestid} title="Aucune observation" text="Les observations enregistrées apparaîtront ici.">
            {#snippet action()}<Button variant="primary" size="sm" href={href('/observations/nouvelle')} testid={WS.emptyCreate}>Nouvelle observation</Button>{/snippet}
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
