<script lang="ts">
  import { useQuery } from '../../lib/data';
  import { href } from '../../app/router.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef } from '../../lib/table/types';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { formatBytes } from '../../lib/ui/format';
  import { adminMessage, getStorage, type AdminStorage } from './api';
  import { col, createGrid, gridHeight } from '../account/kit/grid.svelte';
  import StackedBar from './StackedBar.svelte';
  import { TID } from './testids';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  let extra = $state<AdminStorage['users']>([]);
  let cursor = $state<string | null | undefined>(undefined);
  let loadingMore = $state(false);
  let moreError = $state<string | null>(null);

  const first = useQuery(() => 'admin/storage', (s) => getStorage(null, s));
  const rows = $derived([...(first.data?.users ?? []), ...extra]);
  const nextCursor = $derived(cursor === undefined ? (first.data?.next_cursor ?? null) : cursor);

  $effect(() => {
    void first.data;
    extra = [];
    cursor = undefined;
  });

  async function more() {
    if (!nextCursor) return;
    loadingMore = true;
    moreError = null;
    try {
      const page = await getStorage(nextCursor);
      extra = [...extra, ...page.users];
      cursor = page.next_cursor;
    } catch (e) {
      moreError = adminMessage(e);
    } finally {
      loadingMore = false;
    }
  }

  const quota = $derived(first.data?.video_quota_bytes_per_user ?? 0);
  const percent = (u: AdminStorage['users'][number]) => (quota ? Math.round((u.videos_bytes / quota) * 100) : 0);
  const columns = $derived<ColumnDef<AdminStorage['users'][number]>[]>([
    col('pseudonym', 'Pseudonyme', 200, (u) => u.pseudonym, { rich: true }),
    col('photos', 'Photos', 120, (u) => u.photos_bytes, { align: 'end', text: (u) => formatBytes(u.photos_bytes) }),
    col('videos', 'Vidéos', 120, (u) => u.videos_bytes, { align: 'end', text: (u) => formatBytes(u.videos_bytes) }),
    col('total', 'Total', 120, (u) => u.photos_bytes + u.videos_bytes, { align: 'end', text: (u) => formatBytes(u.photos_bytes + u.videos_bytes) }),
    col('trash', 'Corbeille', 120, (u) => u.trash_bytes, { align: 'end', text: (u) => (u.trash_bytes ? formatBytes(u.trash_bytes) : '–') }),
    col('quota', 'Quota vidéo', 120, percent, { align: 'end', rich: true, text: (u) => `${percent(u)} %` }),
  ]);
  const grid = createGrid(() => columns, [{ key: 'total', desc: true }]);

  const total = $derived(first.data ? first.data.photos_bytes + first.data.videos_bytes + first.data.posters_bytes : 0);
</script>

<section class="adm-page" data-testid={TID.storage.screen}>
  <PageHead title="Stockage" lead="Médias et base de données" />

  {#if first.error}
    <ErrorState title="Stockage indisponible" message={adminMessage(first.error)} onretry={() => first.refresh()} />
  {:else if first.data}
    <div class="adm-card top">
      <StackedBar
        testid={TID.storage.bar}
        label="Médias"
        cap={first.data.media_cap_bytes}
        segments={[
          { label: 'Photos', bytes: first.data.photos_bytes },
          { label: 'Vidéos', bytes: first.data.videos_bytes },
          { label: 'Affiches', bytes: first.data.posters_bytes },
          { label: 'Cartes d’adhérent', bytes: first.data.membership_cards_bytes },
          { label: 'Corbeille', bytes: first.data.trash_bytes },
        ]}
      />
    </div>
    <dl class="figures">
      <div><dt>Total des médias</dt><dd class="tnum" data-testid={TID.storage.total}>{formatBytes(total)}</dd></div>
      <div><dt>Plafond global</dt><dd class="tnum" data-testid={TID.storage.cap}>{first.data.media_cap_bytes ? formatBytes(first.data.media_cap_bytes) : 'Aucun'}</dd></div>
      <div><dt>Cartes d’adhérent</dt><dd class="tnum" data-testid={TID.storage.cards}>{formatBytes(first.data.membership_cards_bytes)}</dd></div>
      <div><dt>Envois en cours</dt><dd class="tnum">{formatBytes(first.data.uploads_in_progress_bytes)}</dd></div>
      <div><dt>Quota vidéo par utilisateur</dt><dd class="tnum" data-testid={TID.storage.quota}>{formatBytes(first.data.video_quota_bytes_per_user)}</dd></div>
      <div><dt>Base de données</dt><dd class="tnum" data-testid={TID.storage.database}>{formatBytes(first.data.database_bytes)}<span class="muted"> + WAL {formatBytes(first.data.wal_bytes)}</span></dd></div>
    </dl>

    <h2 class="sub-h">Utilisateurs par volume</h2>
    {#if rows.length}
      <DataTable
        rows={grid.sorted(rows)}
        {columns}
        visible={grid.visible}
        rowId={(u) => u.user_id}
        density={grid.density}
        sort={grid.sort}
        onsort={grid.setSort}
        ondensity={grid.setDensity}
        onvisible={grid.setVisible}
        defaultVisible={grid.defaults}
        label="Utilisateurs par volume"
        noun={['utilisateur', 'utilisateurs']}
        height={gridHeight(rows.length, grid.density, 12)}
        rowLabel={(u) => u.pseudonym}
        testids={{ row: (id) => TID.storage.user(id) }}
      >
        {#snippet cell(u, c)}
          {#if c.key === 'pseudonym'}
            <a class="rowa" href={href(`/admin/utilisateurs/${u.user_id}`)}>{u.pseudonym}</a>
          {:else}
            <span class={{ 'adm-warn': quota > 0 && u.videos_bytes > quota * 0.9 }}>{percent(u)}&#8239;%</span>
          {/if}
        {/snippet}
      </DataTable>
      <div class="adm-foot">
        <span>{nextCursor ? 'La liste continue.' : ''}</span>
        {#if moreError}<span class="adm-danger" role="alert">{moreError}</span>{/if}
        {#if nextCursor}<Button size="sm" loading={loadingMore} onclick={more} testid={TID.storage.more}>Charger plus</Button>{/if}
      </div>
    {:else}
      <EmptyState title="Aucun média" text="Aucun utilisateur n’a encore de photo ou de vidéo." />
    {/if}
  {:else}
    <Skeleton variant="block" height="96px" />
    <Skeleton variant="rows" rows={6} />
  {/if}
</section>

<style>
  .top {
    padding: var(--space-4);
  }
  .figures {
    display: grid;
    grid-template-columns: repeat(6, minmax(0, 1fr));
    margin: 0;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .figures div {
    padding: var(--space-3) var(--space-4);
    border-right: 1px solid var(--border);
    min-width: 0;
  }
  .figures div:last-child {
    border-right: 0;
  }
  dt {
    font: var(--text-sm);
    color: var(--text-muted);
  }
  dd {
    margin: 0;
    font: var(--title-sm);
  }
  dd .muted {
    font: var(--text-sm);
  }
  .sub-h {
    font: var(--title-sm);
    margin-top: var(--space-2);
  }
  .rowa {
    font-weight: 600;
    color: var(--text);
    text-decoration: none;
  }
  .rowa:hover {
    text-decoration: underline;
  }
</style>
