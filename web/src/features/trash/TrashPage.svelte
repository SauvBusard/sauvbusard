<script lang="ts">
  import RotateCcwIcon from '@lucide/svelte/icons/rotate-ccw';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { api, ApiError } from '../../lib/api';
  import { invalidate } from '../../lib/data/index.svelte';
  import { manager, problemMessage } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef } from '../../lib/table/types';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDate, formatInt } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { createPaged } from '../account/paged.svelte';
  import { col, createGrid, defaultActive, gridHeight } from '../account/kit/grid.svelte';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import { TID } from './testids';
  import TypeIcon from './TypeIcon.svelte';
  import { childrenNote, daysLeft, daysLeftLabel, itemKey, restoreErrorMessage, restoreOrder, TYPE_LABELS, trashLabel, urgency, type TrashItem, type TrashType } from './trash';

  const trash = createPaged<TrashItem>('/me/trash', 100);
  const s = trash.state;
  $effect(() => {
    void trash.reload();
  });

  let selected = $state<Set<string>>(new Set());
  let working = $state(false);
  let purging = $state<TrashItem[] | null>(null);
  let confirmOpen = $state(false);
  let confirming = $state<'purge' | 'empty'>('purge');
  let now = $state(Date.now());

  const items = $derived(s.items);
  const chosen = $derived(items.filter((i) => selected.has(itemKey(i))));
  const allChecked = $derived(items.length > 0 && chosen.length === items.length);

  const idOf = (key: string) => key.slice(key.indexOf(':') + 1);

  const columns: ColumnDef<TrashItem>[] = [
    col('label', 'Libellé', 340, (i) => trashLabel(i), { rich: true }),
    col('type', 'Type', 130, (i) => TYPE_LABELS[i.type]),
    col('deleted', 'Supprimé le', 120, (i) => i.deleted_at, { text: (i) => formatDate(i.deleted_at) }),
    col('left', 'Purge dans', 150, (i) => i.purge_at, { rich: true, text: (i) => daysLeftLabel(daysLeft(i.purge_at, now)) }),
    col('bytes', 'Taille', 90, (i) => i.bytes ?? null, { align: 'end', text: (i) => (i.bytes ? formatBytes(i.bytes) : '–') }),
    col('actions', 'Actions', 84, () => null, { rich: true, text: () => '', exportable: false }),
  ];
  const grid = createGrid(() => columns);
  let active = $state<string | null>(null);
  defaultActive(
    () => items.map(itemKey),
    () => active,
    (id) => (active = id),
  );

  function select(next: string[]) {
    selected = new Set(next);
  }

  async function refreshAll() {
    selected = new Set();
    now = Date.now();
    await Promise.all([trash.reload(), invalidate('trash'), invalidate('observations'), invalidate('nests'), invalidate('media'), manager.reloadMe()]);
  }

  async function restore(list: TrashItem[]) {
    if (working || list.length === 0) return;
    working = true;
    let done = 0;
    const failures: string[] = [];
    try {
      for (const item of restoreOrder(list)) {
        try {
          await api(`/trash/${item.type}/${item.id}/restore`, { method: 'POST' });
          done++;
        } catch (e) {
          failures.push(e instanceof ApiError ? restoreErrorMessage(e.status, e.code) : problemMessage(e));
        }
      }
      await refreshAll();
    } finally {
      working = false;
    }
    if (done) toast(done === 1 ? 'Élément restauré.' : `${formatInt(done)} éléments restaurés.`, { tone: 'success' });
    if (failures.length) toast(failures.length === 1 ? failures[0]! : `${formatInt(failures.length)} éléments n’ont pas pu être restaurés : ${failures[0]}`, { tone: 'error' });
  }

  function askPurge(list: TrashItem[]) {
    purging = list;
    confirming = 'purge';
    confirmOpen = true;
  }

  async function purge() {
    const list = purging ?? [];
    working = true;
    let done = 0;
    let failed = 0;
    try {
      for (const item of list) {
        try {
          await api(`/trash/${item.type}/${item.id}`, { method: 'DELETE' });
          done++;
        } catch {
          failed++;
        }
      }
      await refreshAll();
    } finally {
      working = false;
    }
    if (done) toast(done === 1 ? 'Élément supprimé définitivement.' : `${formatInt(done)} éléments supprimés définitivement.`, { tone: 'success' });
    if (failed) toast(`${formatInt(failed)} élément${failed > 1 ? 's' : ''} n’a pas pu être supprimé.`, { tone: 'error' });
  }

  async function emptyAll() {
    working = true;
    try {
      await api('/me/trash', { method: 'DELETE' });
      await refreshAll();
      toast('Corbeille vidée.', { tone: 'success' });
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
    } finally {
      working = false;
    }
  }

  const purgeMessage = $derived(
    purging && purging.length === 1
      ? `« ${purging[0]?.label ?? ''} » sera effacé ainsi que ses fichiers. Cette action est irréversible.`
      : `${formatInt(purging?.length ?? 0)} éléments seront effacés ainsi que leurs fichiers. Cette action est irréversible.`,
  );
</script>

<section class="trash" data-testid={TID.screen}>
  <PageHead title="Ma corbeille" lead="Ce que vous avez supprimé reste restaurable 90 jours, puis il est effacé définitivement avec ses fichiers.">
    {#snippet actions()}
      <Button icon={RotateCcwIcon} disabled={chosen.length === 0 || working} onclick={() => restore(chosen)} testid={TID.restoreSelected}>Restaurer{chosen.length ? ` (${formatInt(chosen.length)})` : ''}</Button>
      <Button variant="danger" icon={Trash2Icon} disabled={chosen.length === 0 || working} onclick={() => askPurge(chosen)} testid={TID.purgeSelected}>Supprimer définitivement{chosen.length ? ` (${formatInt(chosen.length)})` : ''}</Button>
      <Button variant="danger" disabled={items.length === 0 || working} onclick={() => { confirming = 'empty'; confirmOpen = true; }} testid={TID.empty}>Vider la corbeille</Button>
    {/snippet}
  </PageHead>

  {#if s.error && !s.loaded}
    <ErrorState message="Votre corbeille n’a pas pu être chargée." onretry={() => trash.reload()} />
  {:else if !s.loaded}
    <Skeleton variant="rows" rows={6} />
  {:else if items.length === 0}
    <EmptyState title="La corbeille est vide" text="Les éléments que vous supprimez apparaissent ici pendant 90 jours." icon={Trash2Icon} testid={TID.emptyState} />
  {:else}
    <DataTable
      rows={grid.sorted(items)}
      {columns}
      visible={grid.visible}
      rowId={itemKey}
      selectable
      bind:activeId={active}
      selected={[...selected]}
      onselect={select}
      density={grid.density}
      sort={grid.sort}
      onsort={grid.setSort}
      ondensity={grid.setDensity}
      onvisible={grid.setVisible}
      defaultVisible={grid.defaults}
      label="Ma corbeille"
      noun={['élément', 'éléments']}
      height={gridHeight(items.length, grid.density, 12)}
      rowLabel={(i) => trashLabel(i)}
      testids={{ row: (key) => TID.row(idOf(key)) }}
    >
      {#snippet cell(item, c)}
        {#if c.key === 'label'}
          <span class="label" title={trashLabel(item)}>
            <TypeIcon type={item.type} /><span class="text">{item.label}</span>
            {#if item.children_count}<span class="note" data-testid={TID.children(item.id)}>{childrenNote(item.children_count)}</span>{/if}
          </span>
        {:else if c.key === 'left'}
          <Badge tone={urgency(daysLeft(item.purge_at, now))} testid={TID.daysLeft(item.id)}>{daysLeftLabel(daysLeft(item.purge_at, now))}</Badge>
        {:else}
          <span class="row-actions">
            <IconButton icon={RotateCcwIcon} label="Restaurer {item.label}" size="sm" disabled={working} onclick={() => restore([item])} testid={TID.restore(item.id)} />
            <IconButton icon={Trash2Icon} label="Supprimer définitivement {item.label}" size="sm" disabled={working} onclick={() => askPurge([item])} testid={TID.purge(item.id)} />
          </span>
        {/if}
      {/snippet}
    </DataTable>
    {#if s.cursor}
      <div class="more"><Button size="sm" loading={s.loading} onclick={() => trash.more()}>Afficher plus</Button></div>
    {/if}
  {/if}
</section>

<ConfirmDialog
  bind:open={confirmOpen}
  title={confirming === 'empty' ? 'Vider la corbeille' : 'Supprimer définitivement'}
  message={confirming === 'empty' ? 'Tous vos éléments en corbeille seront effacés avec leurs fichiers. Cette action est irréversible.' : purgeMessage}
  confirmLabel={confirming === 'empty' ? 'Vider la corbeille' : 'Supprimer définitivement'}
  danger
  busy={working}
  onconfirm={() => (confirming === 'empty' ? emptyAll() : purge())}
/>

<style>
  .trash {
    display: grid;
    gap: var(--space-4);
    max-width: 1280px;
    min-width: 0;
  }
  .trash > :global(*) {
    min-width: 0;
  }
  .label {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    min-width: 0;
  }
  .label > :global(svg) {
    flex: none;
    color: var(--text-muted);
  }
  .note {
    flex: none;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .text {
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .row-actions {
    display: inline-flex;
    gap: var(--space-1);
  }
  .more {
    display: flex;
    justify-content: center;
  }
</style>
