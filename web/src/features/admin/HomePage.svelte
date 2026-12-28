<script lang="ts">
  import CircleCheckIcon from '@lucide/svelte/icons/circle-check';
  import CircleXIcon from '@lucide/svelte/icons/circle-x';
  import CircleHelpIcon from '@lucide/svelte/icons/circle-help';
  import { useQuery } from '../../lib/data';
  import { href, navigate } from '../../app/router.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { formatBytes, formatDateTime, formatInt, formatRelative } from '../../lib/ui/format';
  import { adminMessage, getEvents, getHealth, getStorage, getSummary, getUser } from './api';
  import StackedBar from './StackedBar.svelte';
  import { cardsHomeLink, eventParts, newestFirst } from './cards';
  import { pendingAge } from './pending';
  import { TID } from './testids';
  import { shortAt } from './when';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  const summary = useQuery(() => 'admin/summary', (s) => getSummary(s));
  const storage = useQuery(() => 'admin/storage-home', (s) => getStorage(null, s));
  const health = useQuery(() => 'admin/health-home', (s) => getHealth(s));
  const events = useQuery(() => 'admin/events-home', (s) => getEvents({ limit: 10 }, s));

  const recent = $derived(newestFirst(events.data?.items ?? []));
  let names = $state<Record<string, string>>({});
  const asked = new Set<string>();
  const lines = $derived(recent.map((e) => ({ e, p: eventParts(e, names) })));

  $effect(() => {
    const missing = [...new Set(recent.filter((e) => e.target_type === 'user' && !e.detail.pseudonym && !e.detail.name).map((e) => e.target_id))].filter((id) => !asked.has(id));
    for (const id of missing) {
      asked.add(id);
      getUser(id)
        .then((u) => (names = { ...names, [id]: u.pseudonym }))
        .catch(() => undefined);
    }
  });

  const oldest = $derived(pendingAge(summary.data?.oldest_pending_at));
  const dead = $derived(summary.data ? Object.values(summary.data.dead_counts).reduce((a, b) => a + b, 0) : 0);

  function onkeydown(e: KeyboardEvent) {
    if (e.key !== 'a' || e.ctrlKey || e.metaKey || e.altKey) return;
    const t = e.target as HTMLElement | null;
    if (t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName))) return;
    if (document.querySelector('dialog[open]')) return;
    navigate('/admin/validations');
  }

</script>

<svelte:window {onkeydown} />

<section class="adm-page" data-testid={TID.summary.screen}>
  <PageHead title="Administration" lead="Session avec double authentification active" />

  {#if summary.error}
    <ErrorState title="Compteurs indisponibles" message={adminMessage(summary.error)} onretry={() => summary.refresh()} />
  {:else}
    <div class="tiles" style:--cols={summary.data?.membership_cards_to_review ? 6 : 5}>
      {#each [...(summary.data?.membership_cards_to_review ? [{ id: TID.summary.cardsToReview, label: 'Cartes à vérifier', value: summary.data.membership_cards_to_review, note: 'comptes actifs avec une carte remplacée', to: cardsHomeLink(), action: 'Vérifier', warn: false }] : []), { id: TID.summary.pending, label: 'Comptes à valider', value: summary.data?.pending_count, note: !summary.data ? 'à traiter dans la file' : summary.data.pending_count ? 'à traiter dans la file' : 'file vide', to: '/admin/validations', action: 'Traiter', key: 'a', warn: false }, { id: TID.summary.reports, label: 'Signalements', value: summary.data?.open_reports, note: 'cibles avec signalement ouvert', to: '/admin/signalements', action: 'Traiter', warn: false }, { id: TID.summary.deletions, label: 'Suppressions', value: summary.data?.deletion_pending_count, note: 'de compte en cours', to: '/admin/utilisateurs', action: 'Voir', warn: false }, { id: TID.summary.dead, label: 'Comptes inactifs', value: summary.data ? dead : undefined, note: 'inactifs, en attente ou sans synchro', to: '/admin/inactifs', action: 'Voir', warn: false }, { id: TID.summary.trash, label: 'Corbeille', value: summary.data?.trash_items, note: storage.data ? `${formatBytes(storage.data.trash_bytes)} de médias` : 'éléments', to: '/admin/corbeille', action: 'Voir', warn: false }] as tile (tile.id)}
        <div class="tile" data-testid={tile.id}>
          <h2>{tile.label}</h2>
          {#if summary.data}
            <p class="value tnum" data-testid="{tile.id}.value">{formatInt(tile.value)}</p>
          {:else}
            <Skeleton variant="line" width="48px" height="32px" />
          {/if}
          <p class="note">{tile.note}</p>
          {#if tile.id === TID.summary.pending && oldest}
            <p class={['age', oldest.tone]} data-testid={TID.summary.pendingAge} data-tone={oldest.tone}>{oldest.label}</p>
          {/if}
          <a class="go" href={href(tile.to)} data-testid="{tile.id}.link">{tile.action}{#if tile.key}<Kbd keys={tile.key} />{/if}</a>
        </div>
      {/each}
    </div>
  {/if}

  <div class="cols">
    <section class="block" data-testid={TID.summary.storage} aria-labelledby="h-storage">
      <header><h2 id="h-storage">Stockage</h2><a href={href('/admin/stockage')}>Détail</a></header>
      {#if storage.error}
        <ErrorState title="Stockage indisponible" message={adminMessage(storage.error)} onretry={() => storage.refresh()} />
      {:else if storage.data}
        <StackedBar
          label="Médias"
          cap={storage.data.media_cap_bytes}
          segments={[
            { label: 'Photos', bytes: storage.data.photos_bytes },
            { label: 'Vidéos', bytes: storage.data.videos_bytes },
            { label: 'Affiches', bytes: storage.data.posters_bytes },
            { label: 'Cartes d’adhérent', bytes: storage.data.membership_cards_bytes },
            { label: 'Corbeille', bytes: storage.data.trash_bytes },
          ]}
        />
        <p class="line tnum">Base {formatBytes(storage.data.database_bytes)} · journal WAL {formatBytes(storage.data.wal_bytes)}</p>
      {:else}
        <Skeleton variant="rows" rows={3} />
      {/if}
    </section>

    <section class="block" data-testid={TID.summary.health} aria-labelledby="h-health">
      <header><h2 id="h-health">État</h2><a href={href('/admin/etat')}>Détail</a></header>
      {#if health.error}
        <ErrorState title="État indisponible" message={adminMessage(health.error)} onretry={() => health.refresh()} />
      {:else if health.data}
        <ul class="checks">
          <li>{#if health.data.database_ok}<CircleCheckIcon size={16} class="ok" aria-hidden="true" />{:else}<CircleXIcon size={16} class="ko" aria-hidden="true" />{/if}Base {health.data.database_ok ? 'OK' : 'en défaut'}</li>
          <li>{#if health.data.store_ok}<CircleCheckIcon size={16} class="ok" aria-hidden="true" />{:else}<CircleXIcon size={16} class="ko" aria-hidden="true" />{/if}Stockage objet {health.data.store_ok ? 'OK' : 'en défaut'}</li>
          <li>
            {#if health.data.backup.last_replicated_at}<CircleCheckIcon size={16} class="ok" aria-hidden="true" />Sauvegarde {formatRelative(health.data.backup.last_replicated_at)}{:else}<CircleHelpIcon size={16} class="unk" aria-hidden="true" />Sauvegarde inconnue{/if}
          </li>
        </ul>
        <p class="line">Version <span class="mono">{health.data.version}</span> · démarré {formatRelative(health.data.started_at)}</p>
        <p class="line tnum" data-testid={TID.summary.lastExport}>Dernier export des données : {health.data.last_snapshot_at ? shortAt(health.data.last_snapshot_at) : 'aucun'}</p>
      {:else}
        <Skeleton variant="rows" rows={3} />
      {/if}
    </section>
  </div>

  <section class="block" data-testid={TID.summary.events} aria-labelledby="h-events">
    <header><h2 id="h-events">Dernières actions</h2><a href={href('/admin/journal')}>Journal</a></header>
    {#if events.error}
      <ErrorState title="Journal indisponible" message={adminMessage(events.error)} onretry={() => events.refresh()} />
    {:else if events.data}
      {#if events.data.items.length}
        <ol class="events">
          {#each lines as { e, p } (e.id)}
            <li><span class="tnum muted when">{formatDateTime(e.at)}</span><span class="who">{e.actor_pseudonym}</span><span class="what">{p.lead}{#if p.subject}{' '}{#if p.href}<a href={href(p.href)}>{p.subject}</a>{:else}{p.subject}{/if}{/if}{p.trail}</span></li>
          {/each}
        </ol>
      {:else}
        <p class="muted">Aucune action d’administration enregistrée.</p>
      {/if}
    {:else}
      <Skeleton variant="rows" rows={4} />
    {/if}
  </section>
</section>

<style>
  .tiles {
    display: grid;
    grid-template-columns: repeat(var(--cols, 5), minmax(0, 1fr));
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .tile {
    display: grid;
    align-content: start;
    gap: var(--space-1);
    padding: var(--space-3) var(--space-4);
    border-right: 1px solid var(--border);
    min-width: 0;
  }
  .tile:last-child {
    border-right: 0;
  }
  h2 {
    font: var(--text-sm);
    font-weight: 600;
    color: var(--text-muted);
  }
  .value {
    font: var(--title-lg);
    line-height: 2.25rem;
  }
  .note {
    font: var(--text-sm);
    color: var(--text-muted);
    min-height: 2.25rem;
  }
  .tile:has(.age) .note {
    min-height: 0;
  }
  .age {
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .age.warning {
    color: var(--warning-text, var(--warning));
    font-weight: 600;
  }
  .go {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    justify-self: start;
    font: var(--text-sm);
    font-weight: 600;
    color: var(--primary);
    height: 24px;
  }
  .cols {
    display: grid;
    grid-template-columns: minmax(0, 1.2fr) minmax(0, 1fr);
    gap: var(--space-4);
  }
  .block {
    display: grid;
    gap: var(--space-3);
    align-content: start;
    padding: var(--space-3) var(--space-4) var(--space-4);
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
  }
  .block > header {
    display: flex;
    justify-content: space-between;
    align-items: baseline;
  }
  .block > header a {
    font: var(--text-sm);
    color: var(--primary);
  }
  .line {
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .checks {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-1) var(--space-4);
    list-style: none;
    margin: 0;
    padding: 0;
  }
  .checks li {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }
  .checks :global(.ok) {
    color: var(--primary);
  }
  .checks :global(.ko) {
    color: var(--danger);
  }
  .checks :global(.unk) {
    color: var(--text-muted);
  }
  .events {
    list-style: none;
    margin: 0;
    padding: 0;
    font: var(--text-sm);
  }
  .events li {
    display: grid;
    grid-template-columns: 120px 120px 1fr;
    gap: var(--space-3);
    padding: var(--space-1) 0;
    border-top: 1px solid var(--border);
  }
  .events li:first-child {
    border-top: 0;
  }
  .who {
    font-weight: 600;
  }
</style>
