<script lang="ts">
  import UsersIcon from '@lucide/svelte/icons/users';
  import SearchIcon from '@lucide/svelte/icons/search';
  import { navigate, router } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import { setParams } from '../../lib/url';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef } from '../../lib/table/types';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDate, formatDateTime, formatInt } from '../../lib/ui/format';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { GRADES } from '../../lib/session/grades';
  import { ROLE_LABEL, STATUS_LABEL, STATUS_TONE, adminMessage, fullName, getUsers, type AdminUser, type UserSort } from './api';
  import CardBadge from './CardBadge.svelte';
  import { CARD_FILTER_OPTIONS } from './cards';
  import { col, createGrid, defaultActive, gridHeight } from '../account/kit/grid.svelte';
  import { TID } from './testids';
  import { bytesOrDash, sinceLabel } from './when';
  import UserFiche from './UserFiche.svelte';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  let { params }: { params: { id?: string } } = $props();

  const NATURAL_DESC: Record<UserSort, boolean> = { created_at: true, last_seen_at: true, media_bytes: true, pseudonym: false };
  const OPTIONAL = new Set(['email', 'display_name', 'role', 'created', 'synced', 'nests', 'totp', 'card']);

  const seenAt = (u: AdminUser, key: string) => (key === 'seen' ? u.last_seen_at : u.last_sync_at);

  const columns: ColumnDef<AdminUser>[] = [
    col('pseudonym', 'Pseudonyme', 140, (u) => u.pseudonym, { serverSort: 'pseudonym' }),
    col('name', 'Prénom et nom', 150, (u) => fullName(u), { priority: 2, text: (u) => fullName(u) ?? '–' }),
    col('email', 'E-mail', 190, (u) => u.email ?? null, { priority: 4, text: (u) => u.email ?? '–' }),
    col('display_name', 'Nom affiché', 130, (u) => u.display_name, { priority: 5 }),
    col('role', 'Grade', 180, (u) => ROLE_LABEL[u.role], { priority: 3 }),
    col('status', 'État', 95, (u) => STATUS_LABEL[u.status], { rich: true }),
    col('card', 'Carte', 170, (u) => u.membership_card.state, { rich: true, priority: 3, text: (u) => u.membership_card.state }),
    col('created', 'Créé', 95, (u) => u.created_at, { serverSort: 'created_at', text: (u) => formatDate(u.created_at), priority: 4 }),
    col('seen', 'Vu', 115, (u) => u.last_seen_at, { serverSort: 'last_seen_at', rich: true, text: (u) => sinceLabel(u.last_seen_at), priority: 2 }),
    col('synced', 'Synchro', 115, (u) => u.last_sync_at, { rich: true, text: (u) => sinceLabel(u.last_sync_at), priority: 5 }),
    col('observations', 'Observ.', 70, (u) => u.observation_count, { align: 'end', text: (u) => formatInt(u.observation_count), priority: 2 }),
    col('nests', 'Nids', 55, (u) => u.nest_count, { align: 'end', text: (u) => formatInt(u.nest_count), priority: 4 }),
    col('storage', 'Stockage', 90, (u) => u.media_bytes, { align: 'end', serverSort: 'media_bytes', text: (u) => bytesOrDash(u.media_bytes, formatBytes), priority: 3 }),
    col('totp', '2FA', 50, (u) => (u.totp_enabled ? 1 : 0), { text: (u) => (u.totp_enabled ? 'Oui' : '–'), priority: 5 }),
  ];
  const grid = createGrid(() => columns, [{ key: 'created', desc: true }]);
  const serverSort = $derived.by<UserSort>(() => {
    const first = grid.sort[0];
    const column = columns.find((c) => c.key === first?.key);
    const wanted = column?.serverSort as UserSort | undefined;
    return wanted && NATURAL_DESC[wanted] === first!.desc ? wanted : 'created_at';
  });

  const search = $derived(new URLSearchParams(router.search));
  const q = $derived(search.get('q') ?? '');
  const status = $derived(search.get('statut') ?? '');
  const role = $derived(search.get('role') ?? '');
  const card = $derived(search.get('carte') ?? '');
  const selectedId = $derived(params.id ?? null);

  let text = $state(new URLSearchParams(window.location.search).get('q') ?? '');
  let extra = $state<AdminUser[]>([]);
  let nextCursor = $state<string | null>(null);
  let loadingMore = $state(false);
  let moreError = $state<string | null>(null);
  let items = $state<AdminUser[]>([]);
  let width = $state(window.innerWidth);

  const filters = $derived({ status: status || undefined, role: role || undefined, membership_card: card || undefined, q: q || undefined, sort: serverSort });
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

  const rows = $derived(grid.sorted([...items, ...extra]));
  const shown = $derived(selectedId ? grid.visible.filter((k) => !OPTIONAL.has(k)) : grid.visible);
  const inline = $derived(width >= 1280);
  let active = $state<string | null>(null);

  defaultActive(
    () => rows.map((u) => u.id),
    () => active,
    (id) => (active = id),
  );
  $effect(() => {
    if (selectedId) active = selectedId;
  });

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

  const filtered = $derived(!!(q || status || role || card));
</script>

<svelte:window bind:innerWidth={width} />

<div class={['layout', { inline: inline && selectedId, narrow: selectedId }]}>
  <section class="adm-page" data-testid={TID.users.screen}>
    <PageHead title="Utilisateurs" lead="Comptes, grades et volumes. Ouvrez une fiche pour agir sur un compte." />

    <div class="adm-toolbar">
      <div class="grow">
        <TextField label="Rechercher" bind:value={text} icon={SearchIcon} placeholder="Pseudonyme, nom affiché, prénom, nom ou e-mail" autocomplete="off" testid={TID.users.search} />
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
          label="Grade"
          value={role}
          onchange={(e) => setParams({ role: e.currentTarget.value || null }, 'replace')}
          options={[{ value: '', label: 'Tous' }, ...GRADES.map((r) => ({ value: r, label: ROLE_LABEL[r] }))]}
          testid={TID.users.filterRole}
        />
      </div>
      <div class="sel">
        <Select
          label="Carte"
          value={card}
          onchange={(e) => setParams({ carte: e.currentTarget.value || null }, 'replace')}
          options={CARD_FILTER_OPTIONS}
          testid={TID.users.filterCard}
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
      <DataTable
        {rows}
        {columns}
        visible={shown}
        rowId={(u) => u.id}
        bind:activeId={active}
        density={grid.density}
        sort={grid.sort}
        onsort={grid.setSort}
        ondensity={grid.setDensity}
        onvisible={grid.setVisible}
        defaultVisible={grid.defaults}
        onopen={(r) => open(r.id)}
        label="Utilisateurs"
        noun={['utilisateur', 'utilisateurs']}
        height={gridHeight(rows.length, grid.density, 14)}
        rowLabel={(u) => u.pseudonym}
        testids={{ row: (id) => TID.users.row(id) }}
      >
        {#snippet cell(u, c)}
          {#if c.key === 'card'}
            <CardBadge card={u.membership_card} />
          {:else if c.key === 'seen' || c.key === 'synced'}
            <span class="when" title={seenAt(u, c.key) ? formatDateTime(seenAt(u, c.key)!) : undefined}>{sinceLabel(seenAt(u, c.key))}</span>
          {:else}
            <Badge tone={STATUS_TONE[u.status]}>{STATUS_LABEL[u.status]}</Badge>
          {/if}
        {/snippet}
      </DataTable>
      <div class="adm-foot">
        {#if nextCursor}<span>La liste continue.</span>{/if}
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
  .fiche.inline {
    position: sticky;
    top: calc(var(--topbar-height) + var(--space-4));
    height: calc(100vh - var(--topbar-height) - var(--space-8));
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    overflow: hidden;
  }
</style>
