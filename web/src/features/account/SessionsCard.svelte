<script lang="ts">
  import MonitorSmartphoneIcon from '@lucide/svelte/icons/monitor-smartphone';
  import { api } from '../../lib/api';
  import { invalidate, useQuery } from '../../lib/data/index.svelte';
  import { manager } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDateTime, formatRelative } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import Section from './Section.svelte';
  import { deviceLabel, orderSessions, otherSessions, revokeAll, revokedMessage, sessionsApi, type SessionItem } from './sessions';
  import { TID } from './testids';

  const sessions = sessionsApi(api);
  const query = useQuery(
    () => 'me:sessions',
    (signal) => sessions.list(signal),
  );
  const list = $derived(orderSessions(query.data ?? []));
  const others = $derived(otherSessions(list));

  let target = $state<SessionItem | 'others' | null>(null);
  let open = $state(false);
  let busy = $state(false);

  const title = $derived(target === 'others' ? 'Déconnecter les autres sessions' : 'Déconnecter cette session');
  const message = $derived.by(() => {
    if (target === 'others') {
      return `${others.length} ${others.length > 1 ? 'sessions seront déconnectées' : 'session sera déconnectée'}. Vous resterez connecté ici.`;
    }
    if (target?.current) return 'Vous êtes sur cette session : vous serez déconnecté de ce navigateur.';
    return `La session « ${target ? deviceLabel(target) : ''} » sera déconnectée : il faudra s’y reconnecter.`;
  });

  function ask(next: SessionItem | 'others') {
    target = next;
    open = true;
  }

  async function confirm() {
    const chosen = target;
    if (!chosen) return;
    busy = true;
    try {
      const batch = chosen === 'others' ? others : [chosen];
      const outcome = await revokeAll(batch, sessions.revoke);
      toast(revokedMessage(outcome), { tone: outcome.failed ? 'error' : 'success' });
      if (chosen !== 'others' && chosen.current && outcome.revoked) {
        await manager.logout();
        return;
      }
      await invalidate('me');
      await query.refresh();
    } finally {
      busy = false;
    }
  }
</script>

<Section title="Sessions actives" description="Les appareils et navigateurs connectés à votre compte." testid={TID.sessions.section}>
  {#snippet aside()}
    {#if others.length > 0}
      <Button size="sm" variant="secondary" onclick={() => ask('others')} testid={TID.sessions.revokeOthers}>Déconnecter les autres sessions</Button>
    {/if}
  {/snippet}
  {#if query.error && !query.data}
    <ErrorState message="Les sessions n’ont pas pu être chargées." onretry={() => query.refresh()} testid={TID.sessions.error} />
  {:else if !query.data}
    <Skeleton variant="rows" rows={3} />
  {:else if list.length === 0}
    <EmptyState title="Aucune session" text="Aucune session active n’est enregistrée." icon={MonitorSmartphoneIcon} testid={TID.sessions.empty} />
  {:else}
    <div class="sb-table-wrap bleed">
      <table class="sb-table" aria-label="Sessions actives" data-testid={TID.sessions.list}>
        <thead>
          <tr><th>Appareil</th><th class="when">Ouverte le</th><th class="when">Dernière activité</th><th class="act"><span class="sr-only">Action</span></th></tr>
        </thead>
        <tbody>
          {#each list as item, i (item.id)}
            <tr data-testid={TID.sessions.row(i)}>
              <td>
                {deviceLabel(item)}
                {#if item.current}<Badge tone="accent" testid={TID.sessions.current(i)}>Cette session</Badge>{/if}
              </td>
              <td class="when tnum">{formatDateTime(item.created_at)}</td>
              <td class="when tnum" title={formatDateTime(item.last_used_at)}>{formatRelative(item.last_used_at)}</td>
              <td class="act">
                <Button size="sm" variant="quiet" onclick={() => ask(item)} testid={TID.sessions.revoke(i)} aria-label="Déconnecter la session {deviceLabel(item)}">Déconnecter</Button>
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
  {/if}
</Section>

<ConfirmDialog bind:open {title} {message} confirmLabel="Déconnecter" danger {busy} onconfirm={confirm} testid={TID.sessions.confirm} />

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
  .act {
    text-align: right;
    width: 1%;
    white-space: nowrap;
  }
  td :global(.badge) {
    margin-left: var(--space-2);
  }
</style>
