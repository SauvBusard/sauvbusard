<script lang="ts">
  import RotateCcwIcon from '@lucide/svelte/icons/rotate-ccw';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { href } from '../../app/router.svelte';
  import { api } from '../../lib/api';
  import { invalidate, mutate, type BatchOperation, type BatchResult } from '../../lib/data';
  import Badge from '../../lib/ui/Badge.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef } from '../../lib/table/types';
  import Combobox from '../../lib/ui/Combobox.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDate, formatInt } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { adminMessage, getTrash, getUsers, TYPE_LABEL, type TrashItem, type TrashType } from './api';
  import Confirm from './Confirm.svelte';
  import { daysLeft, daysLeftLabel, trashLabel, urgency } from '../trash/trash';
  import TrashThumb from './TrashThumb.svelte';
  import { col, createGrid, defaultActive, gridHeight } from '../account/kit/grid.svelte';
  import { TID } from './testids';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  const key = (t: { type: string; id: string }) => `${t.type}:${t.id}`;

  let type = $state('');
  let author = $state<string | null>(null);
  let authors = $state<{ value: string; label: string }[]>([]);
  let items = $state<TrashItem[]>([]);
  let cursor = $state<string | null>(null);
  let loading = $state(true);
  let more = $state(false);
  let error = $state<unknown>(null);
  let selected = $state<Record<string, boolean>>({});
  let failures = $state<string[]>([]);
  let busy = $state(false);
  let generation = 0;

  const chosen = $derived(items.filter((i) => selected[key(i)]));
  const typeOptions = [{ value: '', label: 'Tous les types' }, ...(Object.keys(TYPE_LABEL) as TrashType[]).map((t) => ({ value: t, label: TYPE_LABEL[t] }))];

  $effect(() => {
    getUsers({ limit: 500, sort: 'pseudonym' })
      .then((p) => (authors = [{ value: '', label: 'Tous les auteurs' }, ...p.items.map((u) => ({ value: u.id, label: u.pseudonym }))]))
      .catch(() => (authors = []));
  });

  async function load(reset: boolean) {
    const run = ++generation;
    if (reset) {
      loading = true;
      selected = {};
    } else more = true;
    error = null;
    try {
      const page = await getTrash({ type: type || null, author_id: author || null, limit: 50, cursor: reset ? null : cursor });
      if (run !== generation) return;
      items = reset ? page.items : [...items, ...page.items];
      cursor = page.next_cursor;
    } catch (e) {
      if (run === generation) error = e;
    } finally {
      if (run === generation) {
        loading = false;
        more = false;
      }
    }
  }

  $effect(() => {
    void type;
    void author;
    void load(true);
  });

  function select(next: string[]) {
    selected = Object.fromEntries(next.map((k) => [k, true]));
  }

  const columns: ColumnDef<TrashItem>[] = [
    col('thumb', 'Aperçu', 64, () => null, { rich: true, text: () => '', exportable: false }),
    col('type', 'Type', 120, (i) => TYPE_LABEL[i.type]),
    col('label', 'Libellé', 280, (i) => trashLabel(i)),
    col('author', 'Auteur', 160, (i) => i.author_pseudonym ?? 'Compte supprimé', { rich: true }),
    col('deleted', 'Supprimé le', 110, (i) => i.deleted_at, { text: (i) => formatDate(i.deleted_at) }),
    col('purge', 'Purge dans', 110, (i) => i.purge_at, { rich: true, text: (i) => daysLeftLabel(daysLeft(i.purge_at)) }),
    col('bytes', 'Taille', 90, (i) => i.bytes ?? null, { align: 'end', text: (i) => (i.bytes ? formatBytes(i.bytes) : '–') }),
    col('actions', 'Actions', 84, () => null, { rich: true, text: () => '', exportable: false }),
  ];
  const grid = createGrid(() => columns);
  let active = $state<string | null>(null);
  defaultActive(
    () => items.map(key),
    () => active,
    (id) => (active = id),
  );

  async function run(op: 'restore' | 'purge', targets: TrashItem[]): Promise<boolean> {
    busy = true;
    failures = [];
    try {
      const batched = targets.filter((t) => t.type !== 'field_day');
      const ops: BatchOperation[] = batched.map((t) => ({ op, type: t.type as BatchOperation['type'], id: t.id }));
      const results: BatchResult[] = ops.length ? await mutate(ops) : [];
      for (const t of targets.filter((x) => x.type === 'field_day')) {
        try {
          await api(op === 'restore' ? `/trash/field_day/${t.id}/restore` : `/trash/field_day/${t.id}`, { method: op === 'restore' ? 'POST' : 'DELETE' });
          results.push({ index: results.length, id: t.id, status: 'applied' });
        } catch (e) {
          results.push({ index: results.length, id: t.id, status: 'forbidden', error: { code: (e as { code?: string }).code ?? 'internal' } } as BatchResult);
        }
      }
      const okIds = new Set(results.filter((r) => r.status === 'applied').map((r) => r.id));
      const bad = targets.filter((t) => !okIds.has(t.id));
      items = items.filter((i) => !okIds.has(i.id));
      selected = Object.fromEntries(Object.entries(selected).filter(([k]) => items.some((i) => key(i) === k)));
      failures = bad.map((t) => `${t.label} : ${adminMessage({ code: results.find((r) => r.id === t.id)?.error?.code ?? 'internal' })}`);
      const done = targets.length - bad.length;
      if (done) {
        toast(op === 'restore' ? `${formatInt(done)} élément${done > 1 ? 's' : ''} restauré${done > 1 ? 's' : ''}.` : `${formatInt(done)} élément${done > 1 ? 's' : ''} supprimé${done > 1 ? 's' : ''} définitivement.`, { tone: 'success' });
      }
      await invalidate('admin');
      return bad.length === 0;
    } catch (e) {
      failures = [adminMessage(e)];
      return false;
    } finally {
      busy = false;
    }
  }

  let purgeTargets = $state<TrashItem[]>([]);
  let purgeOpen = $state(false);
  let purgeDialog = $state<ReturnType<typeof Confirm>>();

  function askPurge(targets: TrashItem[]) {
    purgeTargets = targets;
    purgeOpen = true;
  }

  async function confirmPurge() {
    await run('purge', purgeTargets);
    purgeDialog?.close();
  }
</script>

<section class="adm-page" data-testid={TID.trash.screen}>
  <PageHead title="Corbeille de tous les utilisateurs" lead="Les éléments sont supprimés définitivement 90 jours après leur mise en corbeille.">
    {#snippet actions()}
      <Button variant="secondary" icon={RotateCcwIcon} disabled={chosen.length === 0 || busy} loading={busy} onclick={() => run('restore', chosen)} testid={TID.trash.bulkRestore}>
        Restaurer{chosen.length ? ` (${formatInt(chosen.length)})` : ''}
      </Button>
      <Button variant="danger" icon={Trash2Icon} disabled={chosen.length === 0 || busy} onclick={() => askPurge(chosen)} testid={TID.trash.bulkPurge}>
        Supprimer définitivement{chosen.length ? ` (${formatInt(chosen.length)})` : ''}
      </Button>
    {/snippet}
  </PageHead>

  <div class="adm-toolbar">
    <div class="sel"><Select label="Type" bind:value={type} options={typeOptions} testid={TID.trash.filterType} /></div>
    <div class="sel"><Combobox label="Auteur" bind:value={author} options={authors} placeholder="Tous les auteurs" testid={TID.trash.filterAuthor} /></div>
  </div>

  {#if failures.length}
    <Banner tone="error" ondismiss={() => (failures = [])}>
      {failures.length > 1 ? `${failures.length} opérations ont échoué.` : 'Une opération a échoué.'}
      {failures.slice(0, 3).join(' ')}
    </Banner>
  {/if}

  {#if error}
    <ErrorState title="Corbeille indisponible" message={adminMessage(error)} onretry={() => load(true)} />
  {:else if loading}
    <Skeleton variant="rows" rows={8} />
  {:else if items.length === 0}
    <EmptyState title="La corbeille est vide" text={type || author ? 'Aucun élément ne correspond à ces filtres.' : 'Aucun utilisateur n’a d’élément en corbeille.'} />
  {:else}
    <div class="grid">
      <DataTable
        rows={grid.sorted(items)}
        {columns}
        visible={grid.visible}
        rowId={key}
        selectable
        bind:activeId={active}
        selected={Object.keys(selected).filter((k) => selected[k])}
        onselect={select}
        density={grid.density}
        sort={grid.sort}
        onsort={grid.setSort}
        ondensity={grid.setDensity}
        onvisible={grid.setVisible}
        defaultVisible={grid.defaults}
        label="Corbeille de tous les utilisateurs"
        noun={['élément', 'éléments']}
        height={gridHeight(items.length, grid.density, 12)}
        rowLabel={(i) => trashLabel(i)}
        testids={{
          row: (id) => TID.trash.row(id.slice(0, id.indexOf(':')), id.slice(id.indexOf(':') + 1)),
          check: (id) => TID.trash.select(id.slice(0, id.indexOf(':')), id.slice(id.indexOf(':') + 1)),
          selectAll: TID.trash.selectAll,
        }}
      >
        {#snippet cell(item, c)}
          {#if c.key === 'thumb'}
            <TrashThumb url={item.url_thumb} type={item.type} />
          {:else if c.key === 'purge'}
            <Badge tone={urgency(daysLeft(item.purge_at))}>{daysLeftLabel(daysLeft(item.purge_at))}</Badge>
          {:else if c.key === 'author'}
            {#if item.author_id}<a href={href(`/admin/utilisateurs/${item.author_id}`)}>{item.author_pseudonym ?? 'Compte supprimé'}</a>{:else}<span class="muted">Compte supprimé</span>{/if}
          {:else}
            <span class="row-actions">
              <IconButton icon={RotateCcwIcon} label="Restaurer {item.label}" size="sm" disabled={busy} onclick={() => run('restore', [item])} testid={TID.trash.restore(item.type, item.id)} />
              <IconButton icon={Trash2Icon} label="Supprimer définitivement {item.label}" size="sm" disabled={busy} onclick={() => askPurge([item])} testid={TID.trash.purge(item.type, item.id)} />
            </span>
          {/if}
        {/snippet}
      </DataTable>
    </div>
    {#if cursor}
      <div class="adm-foot">
        <span>La liste continue.</span>
        <Button size="sm" loading={more} onclick={() => load(false)} testid={TID.trash.more}>Charger plus</Button>
      </div>
    {/if}
  {/if}
</section>

<Confirm
  bind:this={purgeDialog}
  bind:open={purgeOpen}
  title={purgeTargets.length > 1 ? `Supprimer définitivement ${purgeTargets.length} éléments` : 'Supprimer définitivement cet élément'}
  consequence="Suppression définitive : les enregistrements et leurs fichiers (photos, vidéos) sont effacés du serveur et ne pourront plus être restaurés, ni par vous ni par leur auteur. Cette action est irréversible."
  confirmLabel="Supprimer définitivement"
  danger
  typed="PURGER"
  {busy}
  onconfirm={confirmPurge}
/>

<style>
  .row-actions {
    display: inline-flex;
    gap: var(--space-1);
  }
</style>
