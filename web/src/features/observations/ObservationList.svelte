<script lang="ts">
  import DownloadIcon from '@lucide/svelte/icons/download';
  import { closePanel, openPanel, panel } from '../../app/panel';
  import { navigate } from '../../app/router.svelte';
  import { mutate } from '../../lib/data';
  import { problemMessage, session } from '../../lib/session/index.svelte';
  import ActionBar from '../../lib/table/ActionBar.svelte';
  import ConflictDialog from '../../lib/table/ConflictDialog.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import FilterBar from '../../lib/table/FilterBar.svelte';
  import { createListController } from '../../lib/table/list.svelte';
  import { csvFileName, toCsv } from '../../lib/table/model';
  import { fullReference, loadFullReference } from '../../lib/table/reference.svelte';
  import SavedViewMenu from '../../lib/table/SavedViewMenu.svelte';
  import { createTablePrefs } from '../../lib/table/tableprefs.svelte';
  import { GRID } from '../../lib/table/testids';
  import type { CellCommit, ColumnDef, OpenRequest } from '../../lib/table/types';
  import { viewerOf } from '../../lib/table/access';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import { setParams } from '../../lib/url';
  import { clearFilterParams } from '../../lib/table/filters';
  import { formatTime } from '../../lib/ui/format';
  import { isTypingTarget } from '../../lib/ui/keys';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import { downloadText } from '../../lib/export/download';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { selection, selectionKey, setHover, setSelection } from '../workspace/selection';
  import { buildObservationColumns, normalizeObservation } from './columns';
  import type { ObsRow } from './types';

  let {
    extra,
    clientFilter,
    embedded = false,
    onrows,
  }: {
    extra?: () => Record<string, string | number | boolean | null | undefined>;
    clientFilter?: (row: ObsRow) => boolean;
    embedded?: boolean;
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

  interface Edit {
    id: string;
    field: string;
    previous: unknown;
    version: string;
  }
  const edits: Edit[] = [];

  let conflict = $state<{
    row: ObsRow;
    column: ColumnDef<ObsRow>;
    value: unknown;
    record: Record<string, unknown> | null;
  } | null>(null);
  let conflictOpen = $state(false);
  let conflictBusy = $state(false);

  $effect(() => {
    void loadFullReference();
  });

  $effect(() => {
    onrows?.(list.rows);
  });

  const selectedIds = $derived(selection.ids.filter((k) => k.startsWith('o:')).map((k) => k.slice(2)));
  const selectedRows = $derived(selectedIds.map((id) => list.byId(id)).filter((r): r is ObsRow => !!r));

  function onselect(ids: string[]) {
    setSelection([...selection.ids.filter((k) => !k.startsWith('o:')), ...ids.map((id) => selectionKey({ kind: 'observation', id }))]);
  }

  function onopen(req: OpenRequest) {
    activeId = req.id;
    if (req.full) navigate(`/observations/${req.id}`);
    else openPanel({ kind: 'observation', id: req.id });
  }

  function exportCsv() {
    const rows = selectedRows.length ? selectedRows : list.rows;
    downloadText(toCsv(rows, columns, (r) => r.id, prefs.visible), csvFileName('observations'));
  }

  function clear() {
    onselect([]);
  }

  function field(row: ObsRow, key: string): unknown {
    return (row as Record<string, unknown>)[key];
  }

  async function applyEdit(row: ObsRow, column: ColumnDef<ObsRow>, value: unknown, ifMatch: string): Promise<void> {
    const editor = column.editor!;
    const previous = field(row, editor.field);
    const results = await mutate([{ op: 'update', type: 'observation', id: row.id, if_match: ifMatch, changes: { [editor.field]: value } }], {
      optimistic: () => list.patch(row.id, { [editor.field]: value } as Partial<ObsRow>),
    });
    const result = results[0];
    if (result && result.status >= 400) {
      list.patch(row.id, { [editor.field]: previous } as Partial<ObsRow>);
      if (result.status === 412 || result.code === 'stale') {
        conflict = { row, column, value, record: (result.record as Record<string, unknown> | undefined) ?? null };
        conflictOpen = true;
        return;
      }
      throw new Error(result.code === 'forbidden' ? 'Modification non permise' : 'Valeur refusée');
    }
    const version = typeof result?.record?.updated_at === 'string' ? result.record.updated_at : null;
    if (version) {
      list.patch(row.id, { updated_at: version });
      const entry: Edit = { id: row.id, field: editor.field, previous, version };
      edits.push(entry);
      toast('Observation modifiée', { undo: () => undoEdit(entry) });
    }
  }

  async function commit(c: CellCommit<ObsRow>): Promise<void> {
    const editor = c.column.editor!;
    const value = editor.toChange ? editor.toChange(c.raw, c.row) : c.raw;
    await applyEdit(c.row, c.column, value, c.row.updated_at);
  }

  async function undoEdit(entry: Edit): Promise<void> {
    const at = edits.indexOf(entry);
    if (at >= 0) edits.splice(at, 1);
    const rollback = list.patch(entry.id, { [entry.field]: entry.previous } as Partial<ObsRow>);
    try {
      const results = await mutate([
        { op: 'update', type: 'observation', id: entry.id, if_match: entry.version, changes: { [entry.field]: entry.previous } },
      ]);
      const result = results[0];
      if (result && result.status >= 400) throw new Error(result.code ?? 'failed');
      if (typeof result?.record?.updated_at === 'string') list.patch(entry.id, { updated_at: result.record.updated_at });
    } catch (e) {
      rollback();
      toast(e instanceof Error && e.message === 'stale' ? 'Annulation impossible : la fiche a changé' : problemMessage(e), { tone: 'error' });
    }
  }

  function conflictRows() {
    if (!conflict) return [];
    const { row, column, value, record } = conflict;
    const mine = column.text({ ...row, [column.editor!.field]: value } as ObsRow);
    const theirs = record ? column.text({ ...row, ...(record as Partial<ObsRow>) } as ObsRow) : '–';
    return [{ label: column.label, mine, theirs }];
  }

  const conflictAt = $derived(typeof conflict?.record?.updated_at === 'string' ? formatTime(conflict.record.updated_at) : null);

  async function keepMine() {
    if (!conflict) return;
    const current = conflict;
    const version = typeof current.record?.updated_at === 'string' ? current.record.updated_at : null;
    if (!version) return;
    conflictBusy = true;
    try {
      await applyEdit(current.row, current.column, current.value, version);
      conflictOpen = false;
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
      conflictOpen = false;
    } finally {
      conflictBusy = false;
    }
  }

  function takeTheirs() {
    conflictOpen = false;
    void list.refresh();
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.defaultPrevented) return;
    const typing = isTypingTarget(event.target);
    if ((event.ctrlKey || event.metaKey) && !event.shiftKey && event.key.toLowerCase() === 'z') {
      if (typing || !edits.length || document.querySelector('dialog[open]')) return;
      event.preventDefault();
      void undoEdit(edits[edits.length - 1]!);
      return;
    }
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
    grid?.focusRow(id);
  }

  export function close(): void {
    closePanel();
  }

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
  {#if selectedRows.length}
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
        <EmptyState title="Aucune observation ne correspond aux filtres" text="Modifiez ou effacez les filtres pour élargir la liste.">
          {#snippet action()}<Button size="sm" onclick={clearFilters}>Effacer les filtres</Button>{/snippet}
        </EmptyState>
      {/snippet}
      {#snippet toolbarEnd()}
        <Button size="sm" variant="quiet" icon={DownloadIcon} onclick={exportCsv} testid={GRID.exportCsv}>Exporter CSV</Button>
      {/snippet}
    </DataTable>
  </div>
</div>

<ConflictDialog bind:open={conflictOpen} rows={conflictRows()} at={conflictAt} busy={conflictBusy} onkeep={keepMine} ontake={takeTheirs} />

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
