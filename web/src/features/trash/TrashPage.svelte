<script lang="ts">
  import RotateCcwIcon from '@lucide/svelte/icons/rotate-ccw';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { api, ApiError } from '../../lib/api';
  import { invalidate } from '../../lib/data/index.svelte';
  import { manager, problemMessage } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDate, formatInt } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { createPaged } from '../account/paged.svelte';
  import { TID } from './testids';
  import TypeIcon from './TypeIcon.svelte';
  import { daysLeft, daysLeftLabel, itemKey, restoreErrorMessage, restoreOrder, TYPE_LABELS, urgency, type TrashItem, type TrashType } from './trash';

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

  function toggle(item: TrashItem, on: boolean) {
    const next = new Set(selected);
    if (on) next.add(itemKey(item));
    else next.delete(itemKey(item));
    selected = next;
  }

  function toggleAll(on: boolean) {
    selected = on ? new Set(items.map(itemKey)) : new Set();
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
      ? `« ${purging[0]?.label} » sera effacé ainsi que ses fichiers. Cette action est irréversible.`
      : `${formatInt(purging?.length ?? 0)} éléments seront effacés ainsi que leurs fichiers. Cette action est irréversible.`,
  );
</script>

<section class="trash" data-testid={TID.screen}>
  <header>
    <div>
      <h1 tabindex="-1">Ma corbeille</h1>
      <p class="lead">Ce que vous avez supprimé reste restaurable 90 jours, puis il est effacé définitivement avec ses fichiers.</p>
    </div>
    <Button variant="danger" icon={Trash2Icon} disabled={items.length === 0 || working} onclick={() => { confirming = 'empty'; confirmOpen = true; }} testid={TID.empty}>Vider la corbeille</Button>
  </header>

  {#if s.error && !s.loaded}
    <ErrorState message="Votre corbeille n’a pas pu être chargée." onretry={() => trash.reload()} />
  {:else if !s.loaded}
    <Skeleton variant="rows" rows={6} />
  {:else if items.length === 0}
    <EmptyState title="La corbeille est vide" text="Les éléments que vous supprimez apparaissent ici pendant 90 jours." icon={Trash2Icon} testid={TID.emptyState} />
  {:else}
    <div class={['bar', { active: chosen.length > 0 }]} aria-live="polite">
      {#if chosen.length > 0}
        <strong class="tnum">{formatInt(chosen.length)} sélectionné{chosen.length > 1 ? 's' : ''}</strong>
        <Button size="sm" icon={RotateCcwIcon} disabled={working} onclick={() => restore(chosen)} testid={TID.restoreSelected}>Restaurer</Button>
        <Button size="sm" variant="danger" icon={Trash2Icon} disabled={working} onclick={() => askPurge(chosen)} testid={TID.purgeSelected}>Supprimer définitivement</Button>
        <Button size="sm" variant="quiet" onclick={() => toggleAll(false)}>Tout désélectionner</Button>
      {:else}
        <span class="muted tnum">{formatInt(items.length)} élément{items.length > 1 ? 's' : ''}</span>
      {/if}
    </div>
    <div class="table">
      <table>
        <thead>
          <tr>
            <th class="check"><Checkbox checked={allChecked} indeterminate={chosen.length > 0 && !allChecked} onchange={(e) => toggleAll(e.currentTarget.checked)} aria-label="Tout sélectionner" /></th>
            <th>Élément</th>
            <th class="type">Type</th>
            <th class="date">Supprimé le</th>
            <th class="left">Jours restants</th>
            <th class="actions"><span class="sr-only">Actions</span></th>
          </tr>
        </thead>
        <tbody>
          {#each items as item (itemKey(item))}
            <tr class={{ selected: selected.has(itemKey(item)) }} data-testid={TID.row(item.id)}>
              <td class="check"><Checkbox checked={selected.has(itemKey(item))} onchange={(e) => toggle(item, e.currentTarget.checked)} aria-label="Sélectionner {item.label}" /></td>
              <td class="label" title={item.label}>
                <TypeIcon type={item.type} />
                <span>{item.label}</span>
                {#if item.bytes}<span class="muted size tnum">{formatBytes(item.bytes)}</span>{/if}
              </td>
              <td class="type muted">{TYPE_LABELS[item.type]}</td>
              <td class="date tnum">{formatDate(item.deleted_at)}</td>
              <td class="left"><Badge tone={urgency(daysLeft(item.purge_at, now))} testid={TID.daysLeft(item.id)}>{daysLeftLabel(daysLeft(item.purge_at, now))}</Badge></td>
              <td class="actions">
                <IconButton icon={RotateCcwIcon} label="Restaurer" size="sm" disabled={working} onclick={() => restore([item])} testid={TID.restore(item.id)} />
                <IconButton icon={Trash2Icon} label="Supprimer définitivement" size="sm" disabled={working} onclick={() => askPurge([item])} testid={TID.purge(item.id)} />
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
    {#if s.cursor}
      <div class="more"><Button variant="secondary" loading={s.loading} onclick={() => trash.more()}>Afficher plus</Button></div>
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
    max-width: 1040px;
  }
  header {
    display: flex;
    align-items: start;
    justify-content: space-between;
    gap: var(--space-6);
  }
  .lead {
    margin-top: var(--space-1);
    color: var(--text-muted);
    max-width: 64ch;
  }
  .bar {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    min-height: var(--control-h);
  }
  .bar.active strong {
    margin-right: var(--space-2);
  }
  .table {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    overflow: hidden;
  }
  table {
    width: 100%;
    border-collapse: collapse;
  }
  th {
    height: var(--head-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    background: var(--surface-muted);
    color: var(--text-muted);
    font: var(--text-xs);
    letter-spacing: 0.04em;
    text-align: left;
    text-transform: uppercase;
    white-space: nowrap;
  }
  td {
    height: var(--row-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    font-size: var(--row-font);
    white-space: nowrap;
  }
  tbody tr:last-child td {
    border-bottom: 0;
  }
  tbody tr:hover {
    background: var(--hover);
  }
  tbody tr.selected {
    background: var(--surface-selected);
  }
  .check {
    width: 1%;
    padding-right: 0;
  }
  .label {
    max-width: 0;
    width: 100%;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .label > :global(svg) {
    display: inline-block;
    margin-right: var(--space-2);
    vertical-align: -3px;
    color: var(--text-muted);
  }
  .size {
    margin-left: var(--space-2);
  }
  .type,
  .date,
  .left,
  .actions {
    width: 1%;
  }
  .actions {
    text-align: right;
  }
  .more {
    display: flex;
    justify-content: center;
  }
</style>
