<script lang="ts">
  import CircleCheckIcon from '@lucide/svelte/icons/circle-check';
  import CircleHelpIcon from '@lucide/svelte/icons/circle-help';
  import CircleXIcon from '@lucide/svelte/icons/circle-x';
  import RotateCwIcon from '@lucide/svelte/icons/rotate-cw';
  import { useQuery } from '../../lib/data';
  import Button from '../../lib/ui/Button.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { formatDateTime, formatRelative } from '../../lib/ui/format';
  import { adminMessage, getHealth } from './api';
  import { TID } from './testids';
  import './admin.css';

  const health = useQuery(() => 'admin/health', (s) => getHealth(s));
</script>

<section class="adm-page" data-testid={TID.health.screen}>
  <header class="adm-head">
    <div>
      <h1 tabindex="-1">État du serveur</h1>
      <p class="sub">Lecture seule : aucune commande n’est disponible depuis le site.</p>
    </div>
    <div class="adm-actions">
      {#if health.updatedAt}<span class="muted tnum">Relevé à {formatDateTime(health.updatedAt)}</span>{/if}
      <Button icon={RotateCwIcon} loading={health.loading} onclick={() => health.refresh()} testid={TID.health.refresh}>Rafraîchir</Button>
    </div>
  </header>

  {#if health.error && !health.data}
    <ErrorState title="État indisponible" message={adminMessage(health.error)} onretry={() => health.refresh()} />
  {:else if health.data}
    {@const h = health.data}
    {@const backupKnown = h.backup.source === 'litestream_metrics' && !!h.backup.last_replicated_at}
    <div class="grid">
      <article class="card" data-testid={TID.health.version}>
        <h2>Version</h2>
        <p class="v mono">{h.version}</p>
        <p class="n">Version du serveur et commit Git de la compilation.</p>
      </article>
      <article class="card" data-testid={TID.health.started}>
        <h2>Démarrage</h2>
        <p class="v tnum">{formatDateTime(h.started_at)}</p>
        <p class="n">{formatRelative(h.started_at)}</p>
      </article>
      <article class="card" data-testid={TID.health.database}>
        <h2>Base de données</h2>
        <p class="v">{#if h.database_ok}<CircleCheckIcon size={18} class="ok" aria-hidden="true" />Fonctionnelle{:else}<CircleXIcon size={18} class="ko" aria-hidden="true" />En défaut{/if}</p>
        <p class="n">SQLite, requête de sonde.</p>
      </article>
      <article class="card" data-testid={TID.health.store}>
        <h2>Stockage objet</h2>
        <p class="v">{#if h.store_ok}<CircleCheckIcon size={18} class="ok" aria-hidden="true" />Fonctionnel{:else}<CircleXIcon size={18} class="ko" aria-hidden="true" />En défaut{/if}</p>
        <p class="n">Type {h.store_kind === 'fs' ? 'disque local' : 'S3'} ; sonde d’écriture, de lecture et de suppression, délai de 5 s.</p>
      </article>
      <article class="card" data-testid={TID.health.purge}>
        <h2>Dernière purge</h2>
        <p class="v tnum">{formatDateTime(h.last_purge_at)}</p>
        <p class="n">Purge quotidienne de la corbeille (90 jours) et des journaux.</p>
      </article>
      <article class="card" data-testid={TID.health.snapshot}>
        <h2>Dernier snapshot</h2>
        <p class="v tnum">{formatDateTime(h.last_snapshot_at)}</p>
        <p class="n">Données publiées pour l’analyse.</p>
      </article>
      <article class="card wide" data-testid={TID.health.backup}>
        <h2>Dernière réplication Litestream</h2>
        {#if backupKnown}
          <p class="v tnum"><CircleCheckIcon size={18} class="ok" aria-hidden="true" />{formatDateTime(h.backup.last_replicated_at)}</p>
          <p class="n">{formatRelative(h.backup.last_replicated_at!)}, d’après les métriques du conteneur de sauvegarde.</p>
        {:else}
          <p class="v"><CircleHelpIcon size={18} class="unk" aria-hidden="true" />Inconnue</p>
          <p class="n">Les métriques de sauvegarde ne sont pas configurées ou injoignables (<span class="mono">LITESTREAM_METRICS_URL</span>). Cela ne signifie pas que la sauvegarde est arrêtée.</p>
        {/if}
      </article>
    </div>
  {:else}
    <Skeleton variant="rows" rows={6} />
  {/if}
</section>

<style>
  .grid {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    border-top: 1px solid var(--border);
    border-left: 1px solid var(--border);
    background: var(--surface);
  }
  .card {
    display: grid;
    align-content: start;
    gap: var(--space-1);
    padding: var(--space-3) var(--space-4) var(--space-4);
    border-right: 1px solid var(--border);
    border-bottom: 1px solid var(--border);
    min-width: 0;
  }
  .card.wide {
    grid-column: span 3;
  }
  h2 {
    font: var(--text-sm);
    font-weight: 600;
    color: var(--text-muted);
  }
  .v {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    font: var(--title-md);
    overflow-wrap: anywhere;
  }
  .v.mono {
    font: 600 1.125rem/1.75rem var(--font-mono);
  }
  .n {
    font: var(--text-sm);
    color: var(--text-muted);
    max-width: 70ch;
  }
  .card :global(.ok) {
    color: var(--primary);
  }
  .card :global(.ko) {
    color: var(--danger);
  }
  .card :global(.unk) {
    color: var(--text-muted);
  }
  @media (max-width: 1100px) {
    .grid {
      grid-template-columns: repeat(2, minmax(0, 1fr));
    }
    .card.wide {
      grid-column: span 2;
    }
  }
</style>
