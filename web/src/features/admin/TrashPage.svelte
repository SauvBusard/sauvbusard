<script lang="ts">
  import ArchiveRestoreIcon from '@lucide/svelte/icons/archive-restore';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import { href } from '../../app/router.svelte';
  import { invalidate, mutate, type BatchOperation } from '../../lib/data';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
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
  import TrashThumb from './TrashThumb.svelte';
  import { TID } from './testids';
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
  const allChecked = $derived(items.length > 0 && chosen.length === items.length);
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

  function days(item: TrashItem): number {
    return Math.max(0, Math.ceil((new Date(item.purge_at).getTime() - Date.now()) / 86_400_000));
  }

  function toggleAll(on: boolean) {
    selected = on ? Object.fromEntries(items.map((i) => [key(i), true])) : {};
  }

  async function run(op: 'restore' | 'purge', targets: TrashItem[]): Promise<boolean> {
    busy = true;
    failures = [];
    try {
      const ops: BatchOperation[] = targets.map((t) => ({ op, type: t.type, id: t.id }));
      const results = await mutate(ops);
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
  <header class="adm-head">
    <div>
      <h1>Corbeille de tous les utilisateurs</h1>
      <p class="sub">Les éléments sont supprimés définitivement 90 jours après leur mise en corbeille.</p>
    </div>
    <div class="adm-actions">
      <Button icon={ArchiveRestoreIcon} disabled={chosen.length === 0 || busy} loading={busy} onclick={() => run('restore', chosen)} testid={TID.trash.bulkRestore}>
        Restaurer{chosen.length ? ` (${formatInt(chosen.length)})` : ''}
      </Button>
      <Button variant="danger" icon={Trash2Icon} disabled={chosen.length === 0 || busy} onclick={() => askPurge(chosen)} testid={TID.trash.bulkPurge}>
        Supprimer définitivement{chosen.length ? ` (${formatInt(chosen.length)})` : ''}
      </Button>
    </div>
  </header>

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
    <div class="adm-table-wrap">
      <table class="adm-table">
        <thead>
          <tr>
            <th class="check"><Checkbox checked={allChecked} indeterminate={chosen.length > 0 && !allChecked} aria-label="Tout sélectionner" onchange={(e) => toggleAll(e.currentTarget.checked)} testid={TID.trash.selectAll} /></th>
            <th></th>
            <th>Type</th>
            <th>Libellé</th>
            <th>Auteur</th>
            <th>Supprimé le</th>
            <th>Purge dans</th>
            <th class="num">Taille</th>
            <th><span class="sr-only">Actions</span></th>
          </tr>
        </thead>
        <tbody>
          {#each items as item (key(item))}
            <tr aria-selected={!!selected[key(item)]} data-testid={TID.trash.row(item.type, item.id)}>
              <td class="check"><Checkbox checked={!!selected[key(item)]} onchange={(e) => (selected[key(item)] = e.currentTarget.checked)} aria-label="Sélectionner {item.label}" testid={TID.trash.select(item.type, item.id)} /></td>
              <td><TrashThumb url={item.url_thumb} type={item.type} /></td>
              <td>{TYPE_LABEL[item.type]}</td>
              <td class="wide" title={item.label}>{item.label}</td>
              <td>
                {#if item.author_id}<a href={href(`/admin/utilisateurs/${item.author_id}`)}>{item.author_pseudonym ?? 'compte supprimé'}</a>{:else}<span class="muted">Compte supprimé</span>{/if}
              </td>
              <td class="tnum">{formatDate(item.deleted_at)}</td>
              <td class={['tnum', { 'adm-warn': days(item) <= 7 }]}>{days(item) <= 7 ? '⚠ ' : ''}{formatInt(days(item))} j</td>
              <td class="num">{item.bytes ? formatBytes(item.bytes) : '—'}</td>
              <td class="act">
                <span class="row-actions">
                  <IconButton icon={ArchiveRestoreIcon} label="Restaurer {item.label}" size="sm" disabled={busy} onclick={() => run('restore', [item])} testid={TID.trash.restore(item.type, item.id)} />
                  <IconButton icon={Trash2Icon} label="Supprimer définitivement {item.label}" size="sm" disabled={busy} onclick={() => askPurge([item])} testid={TID.trash.purge(item.type, item.id)} />
                </span>
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
    <div class="adm-foot">
      <span>{formatInt(items.length)} élément{items.length > 1 ? 's' : ''} affiché{items.length > 1 ? 's' : ''}{cursor ? ' (la liste continue)' : ''}</span>
      {#if cursor}<Button loading={more} onclick={() => load(false)} testid={TID.trash.more}>Charger plus</Button>{/if}
    </div>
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
