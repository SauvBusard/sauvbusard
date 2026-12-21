<script lang="ts">
  import { useQuery } from '../../lib/data';
  import { href } from '../../app/router.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { formatBytes } from '../../lib/ui/format';
  import { adminMessage, getStorage, type AdminStorage } from './api';
  import StackedBar from './StackedBar.svelte';
  import { TID } from './testids';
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

  const total = $derived(first.data ? first.data.photos_bytes + first.data.videos_bytes + first.data.posters_bytes : 0);
</script>

<section class="adm-page" data-testid={TID.storage.screen}>
  <header class="adm-head">
    <div>
      <h1 tabindex="-1">Stockage</h1>
      <p class="sub">Médias et base de données</p>
    </div>
  </header>

  {#if first.error}
    <ErrorState title="Stockage indisponible" message={adminMessage(first.error)} onretry={() => first.refresh()} />
  {:else if first.data}
    {@const s = first.data}
    <div class="adm-card top">
      <StackedBar
        testid={TID.storage.bar}
        label="Médias"
        cap={s.media_cap_bytes}
        segments={[
          { label: 'Photos', bytes: s.photos_bytes },
          { label: 'Vidéos', bytes: s.videos_bytes },
          { label: 'Affiches', bytes: s.posters_bytes },
          { label: 'Corbeille', bytes: s.trash_bytes },
        ]}
      />
    </div>
    <dl class="figures">
      <div><dt>Total des médias</dt><dd class="tnum" data-testid={TID.storage.total}>{formatBytes(total)}</dd></div>
      <div><dt>Plafond global</dt><dd class="tnum" data-testid={TID.storage.cap}>{s.media_cap_bytes ? formatBytes(s.media_cap_bytes) : 'Aucun'}</dd></div>
      <div><dt>Envois en cours</dt><dd class="tnum">{formatBytes(s.uploads_in_progress_bytes)}</dd></div>
      <div><dt>Quota vidéo par utilisateur</dt><dd class="tnum" data-testid={TID.storage.quota}>{formatBytes(s.video_quota_bytes_per_user)}</dd></div>
      <div><dt>Base de données</dt><dd class="tnum" data-testid={TID.storage.database}>{formatBytes(s.database_bytes)}<span class="muted"> + WAL {formatBytes(s.wal_bytes)}</span></dd></div>
    </dl>

    <h2 class="sub-h">Utilisateurs par volume</h2>
    {#if rows.length}
      <div class="adm-table-wrap">
        <table class="adm-table">
          <thead>
            <tr><th>Pseudonyme</th><th class="num">Photos</th><th class="num">Vidéos</th><th class="num">Total</th><th class="num">Corbeille</th><th class="num">Quota vidéo</th></tr>
          </thead>
          <tbody>
            {#each rows as u (u.user_id)}
              <tr data-testid={TID.storage.user(u.user_id)}>
                <td><a class="rowa" href={href(`/admin/utilisateurs/${u.user_id}`)}>{u.pseudonym}</a></td>
                <td class="num">{formatBytes(u.photos_bytes)}</td>
                <td class="num">{formatBytes(u.videos_bytes)}</td>
                <td class="num"><b>{formatBytes(u.photos_bytes + u.videos_bytes)}</b></td>
                <td class="num">{u.trash_bytes ? formatBytes(u.trash_bytes) : '–'}</td>
                <td class={["num", { "adm-warn": u.videos_bytes > s.video_quota_bytes_per_user * 0.9 }]}>{s.video_quota_bytes_per_user ? Math.round((u.videos_bytes / s.video_quota_bytes_per_user) * 100) : 0}&#8239;%</td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
      <div class="adm-foot">
        <span class="tnum">{rows.length} utilisateur{rows.length > 1 ? 's' : ''} affiché{rows.length > 1 ? 's' : ''}</span>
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
    grid-template-columns: repeat(5, minmax(0, 1fr));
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
  }
</style>
