<script lang="ts">
  import ShieldAlertIcon from '@lucide/svelte/icons/shield-alert';
  import { api } from '../../lib/api';
  import { useQuery } from '../../lib/data/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDateTime } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { eventLabel, newEventCount, type SecurityEvent } from './labels';
  import { readSeen, writeSeen } from './seen';
  import Section from './Section.svelte';
  import { TID } from './testids';

  const query = useQuery(
    () => 'me:security-events',
    (signal) => api<SecurityEvent[]>('/me/security-events', { signal }),
  );
  const seenAt = readSeen();
  const events = $derived(query.data ?? []);
  const isNew = (event: SecurityEvent) => !!seenAt && event.at > seenAt;
  const fresh = $derived(newEventCount(events, seenAt));

  $effect(() => {
    const newest = events[0]?.at;
    if (newest && (!seenAt || newest > seenAt)) writeSeen(newest);
  });
</script>

<Section title="Journal de sécurité" description="Les actions sensibles sur votre compte pendant les 12 derniers mois.">
  {#snippet aside()}
    {#if fresh > 0}<Badge tone="warning">{fresh} nouveau{fresh > 1 ? 'x' : ''}</Badge>{/if}
  {/snippet}
  {#if query.error && !query.data}
    <ErrorState message="Le journal n’a pas pu être chargé." onretry={() => query.refresh()} />
  {:else if !query.data}
    <Skeleton variant="rows" rows={4} />
  {:else if events.length === 0}
    <EmptyState title="Aucun événement" text="Rien à signaler sur votre compte." icon={ShieldAlertIcon} testid={TID.events.empty} />
  {:else}
    <div class="sb-table-wrap bleed">
    <table class="sb-table" aria-label="Journal de sécurité" data-testid={TID.events.list}>
      <thead><tr><th>Événement</th><th class="when">Date</th></tr></thead>
      <tbody>
        {#each events as event, i (event.at + event.kind + i)}
          <tr class={{ fresh: isNew(event) }} data-testid={TID.events.row(i)}>
            <td>
              {eventLabel(event)}
              {#if event.by_admin}<span class="muted by">par un administrateur</span>{/if}
              {#if isNew(event)}<Badge tone="warning" testid={TID.events.fresh(i)}>Nouveau</Badge>{/if}
            </td>
            <td class="when tnum">{formatDateTime(event.at)}</td>
          </tr>
        {/each}
      </tbody>
    </table>
    </div>
  {/if}
</Section>

<style>
  .bleed {
    margin: calc(-1 * var(--space-4));
    border: 0;
    border-radius: 0;
  }
  .bleed :global(th:first-child),
  .bleed :global(td:first-child) {
    padding-left: var(--space-4);
  }
  .bleed :global(th:last-child),
  .bleed :global(td:last-child) {
    padding-right: var(--space-4);
  }
  .sb-table tr.fresh td {
    background: var(--warning-surface);
  }
  .by {
    margin-left: var(--space-2);
    font: var(--text-sm);
  }
</style>
