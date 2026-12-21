<script lang="ts">
  import { untrack } from 'svelte';
  import UserXIcon from '@lucide/svelte/icons/user-x';
  import { href } from '../../app/router.svelte';
  import { invalidate, useQuery } from '../../lib/data';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDate, formatInt, formatRelative } from '../../lib/ui/format';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { ROLE_LABEL, STATUS_LABEL, adminMessage, bulkUsers, getSummary, getUsers, type AdminUser, type DeadKind } from './api';
  import Confirm from './Confirm.svelte';
  import { TID } from './testids';
  import './admin.css';

  const EXPLAIN: Record<DeadKind, string> = {
    inactive: 'Aucune activité depuis plus de 365 jours.',
    pending_stale: 'Inscription en attente de validation depuis plus de 14 jours.',
    never_synced: 'Compte actif depuis plus de 30 jours sans aucune synchronisation.',
  };

  let tab = $state('inactive');
  const kind = $derived(tab as DeadKind);
  let selected = $state<Set<string>>(new Set());
  let mode = $state('anonymise');
  let open = $state(false);
  let busy = $state(false);
  let error = $state<string | null>(null);
  let failures = $state<{ pseudonym: string; message: string }[]>([]);
  let confirm = $state<ReturnType<typeof Confirm>>();

  const summary = useQuery(
    () => 'admin/summary',
    (signal) => getSummary(signal),
  );
  const list = useQuery(
    () => `admin/users?dead=${kind}`,
    (signal) => getUsers({ dead: kind, sort: 'last_seen_at', limit: 200 }, signal),
  );

  const counts = $derived(summary.data?.dead_counts);
  const tabs = $derived([
    { value: 'inactive', label: 'Inactifs 365 j', count: counts?.inactive },
    { value: 'pending_stale', label: 'En attente depuis plus de 14 jours', count: counts?.pending_stale },
    { value: 'never_synced', label: 'Jamais synchronisés', count: counts?.never_synced },
  ]);

  let rows = $state<AdminUser[]>([]);
  let current = $state<DeadKind | null>(null);

  $effect(() => {
    void kind;
    rows = [];
    current = null;
    selected = new Set();
    failures = [];
  });

  $effect(() => {
    const data = list.data;
    if (!data) return;
    untrack(() => {
      rows = data.items;
      current = kind;
      selected = new Set();
    });
  });

  const ready = $derived(current === kind);
  const allSelected = $derived(rows.length > 0 && selected.size === rows.length);
  const someSelected = $derived(selected.size > 0 && !allSelected);
  const count = $derived(selected.size);
  const word = $derived(`effacer ${count}`);

  function toggle(id: string) {
    const next = new Set(selected);
    if (next.has(id)) next.delete(id);
    else next.add(id);
    selected = next;
  }

  function toggleAll() {
    selected = allSelected ? new Set() : new Set(rows.map((u) => u.id));
  }

  function ask() {
    error = null;
    mode = 'anonymise';
    open = true;
  }

  async function erase() {
    busy = true;
    error = null;
    try {
      const targets = [...selected];
      const res = await bulkUsers(mode === 'delete' ? 'delete' : 'delete_anonymise', targets);
      const ok = new Set(res.results.filter((r) => r.ok).map((r) => r.user_id));
      failures = res.results
        .filter((r) => !r.ok)
        .map((r) => ({ pseudonym: rows.find((u) => u.id === r.user_id)?.pseudonym ?? r.user_id, message: r.error?.detail ?? r.error?.title ?? 'Échec' }));
      rows = rows.filter((u) => !ok.has(u.id));
      selected = new Set();
      toast(`${formatInt(ok.size)} compte(s) effacé(s)${failures.length ? `, ${formatInt(failures.length)} en échec` : ''}.`, { tone: failures.length ? 'error' : 'success' });
      confirm?.close();
      void summary.refresh();
      void invalidate('admin');
    } catch (e) {
      error = adminMessage(e);
    } finally {
      busy = false;
    }
  }

  function when(u: AdminUser): string {
    if (kind === 'inactive') return `${formatRelative(u.last_seen_at)}`;
    if (kind === 'pending_stale') return formatDate(u.created_at);
    return u.status_changed_at ? formatDate(u.status_changed_at) : formatDate(u.created_at);
  }
  const whenLabel = $derived(kind === 'inactive' ? 'Dernière activité' : kind === 'pending_stale' ? 'Inscrit le' : 'Actif depuis');
</script>

<section class="adm-page" data-testid={TID.dead.screen}>
  <div class="adm-head">
    <div>
      <h1>Comptes inactifs</h1>
      <p class="sub">{EXPLAIN[kind]}</p>
    </div>
    <div class="adm-actions">
      <Button size="sm" onclick={toggleAll} disabled={!rows.length} testid={TID.dead.selectAll}>{allSelected ? 'Tout désélectionner' : 'Tout sélectionner'}</Button>
      <Button size="sm" variant="danger" disabled={!count} onclick={ask} testid={TID.dead.bulkDelete}>Effacer{count ? ` (${formatInt(count)})` : ''}…</Button>
    </div>
  </div>

  <Tabs {tabs} bind:value={tab} label="Type de compte inactif" testid="admin.dead.filter" />

  {#if failures.length}
    <div class="failures" role="alert">
      <strong>{formatInt(failures.length)} compte(s) non effacé(s)</strong>
      <ul>{#each failures as f (f.pseudonym)}<li><span class="mono">{f.pseudonym}</span> : {f.message}</li>{/each}</ul>
    </div>
  {/if}

  {#if list.error && !ready}
    <ErrorState message={adminMessage(list.error)} onretry={() => list.refresh()} />
  {:else if !ready}
    <Skeleton variant="rows" rows={5} />
  {:else if !rows.length}
    <EmptyState icon={UserXIcon} title="Aucun compte dans cette catégorie" text="Rien à nettoyer pour le moment." />
  {:else}
    <div class="adm-table-wrap">
      <table class="adm-table" aria-label="Comptes inactifs">
        <thead>
          <tr>
            <th class="check"><Checkbox checked={allSelected} indeterminate={someSelected} label="Tout sélectionner" onchange={toggleAll}><span class="sr-only">Tout sélectionner</span></Checkbox></th>
            <th>Pseudonyme</th>
            <th>Rôle</th>
            <th>État</th>
            <th>{whenLabel}</th>
            <th class="num">Observ.</th>
            <th class="num">Stockage</th>
          </tr>
        </thead>
        <tbody>
          {#each rows as u (u.id)}
            <tr aria-selected={selected.has(u.id)} data-testid={TID.dead.row(u.id)}>
              <td class="check"><Checkbox checked={selected.has(u.id)} label="Sélectionner {u.pseudonym}" onchange={() => toggle(u.id)} testid={TID.dead.select(u.id)}><span class="sr-only">Sélectionner {u.pseudonym}</span></Checkbox></td>
              <td><a class="name" href={href(`/admin/utilisateurs/${u.id}`)}>{u.pseudonym}</a></td>
              <td>{ROLE_LABEL[u.role]}</td>
              <td>{STATUS_LABEL[u.status]}</td>
              <td class="tnum">{when(u)}</td>
              <td class="num">{formatInt(u.observation_count)}</td>
              <td class="num">{formatBytes(u.media_bytes)}</td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
    <div class="adm-foot"><span class="tnum">{formatInt(rows.length)} compte{rows.length > 1 ? 's' : ''}{list.data?.next_cursor ? ', premiers 200 affichés' : ''}</span></div>
  {/if}
</section>

<Confirm
  bind:this={confirm}
  bind:open
  title="Effacer {formatInt(count)} compte{count > 1 ? 's' : ''}"
  consequence={mode === 'delete'
    ? `${formatInt(count)} compte(s) seront supprimés avec toutes leurs observations, nids et médias. Cette action est irréversible.`
    : `${formatInt(count)} compte(s) seront effacés, leurs observations conservées sous un pseudonyme anonyme. Cette action est irréversible.`}
  confirmLabel="Effacer définitivement"
  danger
  typed={word}
  {busy}
  {error}
  onconfirm={erase}
>
  <RadioGroup
    label="Mode d’effacement"
    bind:value={mode}
    options={[
      { value: 'anonymise', label: 'Anonymiser' },
      { value: 'delete', label: 'Tout supprimer' },
    ]}
    testid={TID.dead.mode}
  />
</Confirm>

<style>
  .name {
    color: var(--text);
    font-weight: 600;
    text-decoration: none;
  }
  .name:hover {
    text-decoration: underline;
  }
  .failures {
    padding: var(--space-3) var(--space-4);
    background: var(--danger-surface);
    border: 1px solid var(--danger);
    border-radius: var(--radius-card);
  }
  .failures ul {
    margin: var(--space-1) 0 0;
    padding-left: var(--space-4);
  }
</style>
