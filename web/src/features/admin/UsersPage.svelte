<script lang="ts">
  import UsersIcon from '@lucide/svelte/icons/users';
  import SearchIcon from '@lucide/svelte/icons/search';
  import { navigate, router } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import { setParams } from '../../lib/url';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDate, formatInt, formatRelative } from '../../lib/ui/format';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { ROLE_LABEL, STATUS_LABEL, STATUS_TONE, adminMessage, getUsers, type AdminUser, type UserSort } from './api';
  import { TID } from './testids';
  import UserFiche from './UserFiche.svelte';
  import './admin.css';

  let { params }: { params: { id?: string } } = $props();

  const SORTS: { value: UserSort; label: string }[] = [
    { value: 'created_at', label: 'Inscription (récents d’abord)' },
    { value: 'last_seen_at', label: 'Dernière activité' },
    { value: 'media_bytes', label: 'Stockage (volumineux d’abord)' },
    { value: 'pseudonym', label: 'Pseudonyme (A à Z)' },
  ];

  const search = $derived(new URLSearchParams(router.search));
  const q = $derived(search.get('q') ?? '');
  const status = $derived(search.get('statut') ?? '');
  const role = $derived(search.get('role') ?? '');
  const sort = $derived((search.get('tri') as UserSort | null) ?? 'created_at');
  const selectedId = $derived(params.id ?? null);

  let text = $state(new URLSearchParams(window.location.search).get('q') ?? '');
  let extra = $state<AdminUser[]>([]);
  let nextCursor = $state<string | null>(null);
  let loadingMore = $state(false);
  let moreError = $state<string | null>(null);
  let items = $state<AdminUser[]>([]);
  let width = $state(window.innerWidth);

  const filters = $derived({ status: status || undefined, role: role || undefined, q: q || undefined, sort });
  const key = $derived(`admin/users?${new URLSearchParams(Object.entries(filters).filter(([, v]) => v) as [string, string][]).toString()}`);
  const query = useQuery(
    () => key,
    (signal) => getUsers({ ...filters, limit: 50 }, signal),
  );

  $effect(() => {
    const data = query.data;
    if (!data) return;
    items = data.items;
    nextCursor = data.next_cursor;
    extra = [];
    moreError = null;
  });

  $effect(() => {
    void key;
    items = [];
    nextCursor = null;
  });

  $effect(() => {
    const value = text.trim();
    if (value === q) return;
    const t = setTimeout(() => setParams({ q: value || null }, 'replace'), 250);
    return () => clearTimeout(t);
  });

  const rows = $derived([...items, ...extra]);
  const inline = $derived(width >= 1280);

  async function more() {
    if (!nextCursor) return;
    loadingMore = true;
    moreError = null;
    try {
      const page = await getUsers({ ...filters, limit: 50, cursor: nextCursor });
      extra = [...extra, ...page.items];
      nextCursor = page.next_cursor;
    } catch (e) {
      moreError = adminMessage(e);
    } finally {
      loadingMore = false;
    }
  }

  function open(id: string) {
    navigate(`/admin/utilisateurs/${id}${router.search}`);
  }

  function closeFiche() {
    navigate(`/admin/utilisateurs${router.search}`);
  }

  function changed(user: AdminUser) {
    items = items.map((u) => (u.id === user.id ? user : u));
    extra = extra.map((u) => (u.id === user.id ? user : u));
  }

  function erased(id: string) {
    items = items.filter((u) => u.id !== id);
    extra = extra.filter((u) => u.id !== id);
    closeFiche();
  }

  const filtered = $derived(!!(q || status || role));
</script>

<svelte:window bind:innerWidth={width} />

<div class={['layout', { inline: inline && selectedId, narrow: selectedId }]}>
  <section class="adm-page" data-testid={TID.users.screen}>
    <div class="adm-head">
      <div>
        <h1>Utilisateurs</h1>
        <p class="sub">Comptes, rôles et volumes. Ouvrez une fiche pour agir sur un compte.</p>
      </div>
    </div>

    <div class="adm-toolbar">
      <div class="grow">
        <TextField label="Rechercher" bind:value={text} icon={SearchIcon} placeholder="Pseudonyme ou nom affiché" autocomplete="off" testid={TID.users.search} />
      </div>
      <div class="sel">
        <Select
          label="État"
          value={status}
          onchange={(e) => setParams({ statut: e.currentTarget.value || null }, 'replace')}
          options={[{ value: '', label: 'Tous' }, ...(['pending', 'active', 'rejected', 'suspended'] as const).map((s) => ({ value: s, label: STATUS_LABEL[s] }))]}
          testid={TID.users.filterStatus}
        />
      </div>
      <div class="sel">
        <Select
          label="Rôle"
          value={role}
          onchange={(e) => setParams({ role: e.currentTarget.value || null }, 'replace')}
          options={[{ value: '', label: 'Tous' }, ...(['observer', 'coordinator', 'admin'] as const).map((r) => ({ value: r, label: ROLE_LABEL[r] }))]}
          testid={TID.users.filterRole}
        />
      </div>
      <div class="sel wide">
        <Select
          label="Tri"
          value={sort}
          onchange={(e) => setParams({ tri: e.currentTarget.value === 'created_at' ? null : e.currentTarget.value }, 'replace')}
          options={SORTS}
          testid={TID.users.sort}
        />
      </div>
    </div>

    {#if query.error && !rows.length}
      <ErrorState message={adminMessage(query.error)} onretry={() => query.refresh()} />
    {:else if query.loading && !rows.length}
      <Skeleton variant="rows" rows={8} />
    {:else if !rows.length}
      <EmptyState
        icon={UsersIcon}
        title={filtered ? 'Aucun utilisateur ne correspond' : 'Aucun utilisateur'}
        text={filtered ? 'Modifiez la recherche ou les filtres.' : undefined}
      />
    {:else}
      <div class="adm-table-wrap">
        <table class="adm-table" aria-label="Utilisateurs">
          <thead>
            <tr>
              <th>Pseudonyme</th>
              <th class="opt">Nom affiché</th>
              <th>Rôle</th>
              <th>État</th>
              <th class="opt">Créé</th>
              <th>Vu</th>
              <th class="opt">Synchro</th>
              <th class="num">Observ.</th>
              <th class="num">Nids</th>
              <th class="num">Stockage</th>
              <th class="opt">2FA</th>
            </tr>
          </thead>
          <tbody>
            {#each rows as u (u.id)}
              <tr class="link" data-active={selectedId === u.id} data-testid={TID.users.row(u.id)} onclick={() => open(u.id)}>
                <td><button type="button" class="rowlink" onclick={(e) => { e.stopPropagation(); open(u.id); }}>{u.pseudonym}</button></td>
                <td class="opt" title={u.display_name ?? ''}>{u.display_name ?? '—'}</td>
                <td>{ROLE_LABEL[u.role]}</td>
                <td><Badge tone={STATUS_TONE[u.status]}>{STATUS_LABEL[u.status]}</Badge></td>
                <td class="tnum opt">{formatDate(u.created_at)}</td>
                <td class="tnum" title={u.last_seen_at}>{formatRelative(u.last_seen_at)}</td>
                <td class="tnum opt">{u.last_sync_at ? formatRelative(u.last_sync_at) : '—'}</td>
                <td class="num">{formatInt(u.observation_count)}</td>
                <td class="num">{formatInt(u.nest_count)}</td>
                <td class="num">{formatBytes(u.media_bytes)}</td>
                <td class="opt">{u.totp_enabled ? 'Oui' : '—'}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
      <div class="adm-foot">
        <span class="tnum">{formatInt(rows.length)} utilisateur{rows.length > 1 ? 's' : ''} affiché{rows.length > 1 ? 's' : ''}{nextCursor ? ' (suite disponible)' : ''}</span>
        {#if moreError}<span class="adm-danger" role="alert">{moreError}</span>{/if}
        {#if nextCursor}<Button size="sm" loading={loadingMore} onclick={more} testid={TID.users.more}>Charger plus</Button>{/if}
      </div>
    {/if}
  </section>

  {#if selectedId}
    <div class={['fiche', { inline }]}>
      {#key selectedId}
        <UserFiche id={selectedId} modal={!inline} onclose={closeFiche} onchange={changed} onerased={erased} />
      {/key}
    </div>
  {/if}
</div>

<style>
  .layout {
    display: block;
  }
  .layout.inline {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto;
    gap: var(--space-4);
    align-items: start;
  }
  .layout :global(.adm-page) {
    max-width: none;
  }
  .layout.narrow :global(.opt) {
    display: none;
  }
  .fiche.inline {
    position: sticky;
    top: calc(var(--topbar-height) + var(--space-4));
    height: calc(100vh - var(--topbar-height) - var(--space-8));
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    overflow: hidden;
  }
  .adm-toolbar :global(.sel.wide) {
    min-width: 230px;
  }
</style>
