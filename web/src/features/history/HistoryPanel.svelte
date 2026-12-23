<script lang="ts">
  import { useQuery } from '../../lib/data';
  import Badge from '../../lib/ui/Badge.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { listVersions, versionsKey, type ContentVersion, type VersionedType } from './api';
  import DiffDialog from './DiffDialog.svelte';
  import { actorLabel, historyReadFailure, previousVersion, viaLabel, whenLabel } from './format';
  import RevertDialog from './RevertDialog.svelte';
  import { TID } from './testids';
  import type { DiffTarget, RevertTarget } from './types';

  let { type, id }: { type: VersionedType; id: string } = $props();

  const query = useQuery(
    () => versionsKey(type, id),
    (signal) => listVersions(type, id, signal),
  );

  const list = $derived(query.data);
  const current = $derived(list?.current_version ?? null);

  let staleMessage = $state<string | null>(null);
  let diffOpen = $state(false);
  let diffTarget = $state<DiffTarget | null>(null);
  let revertOpen = $state(false);
  let revertTarget = $state<RevertTarget | null>(null);

  $effect(() => {
    void id;
    staleMessage = null;
  });

  function compare(item: ContentVersion) {
    if (current === null) return;
    diffTarget =
      item.version === current
        ? { type, id, from: item.version - 1, to: item.version, current, preloaded: item.changes }
        : { type, id, from: item.version, to: current, current };
    diffOpen = true;
  }

  function revert(item: ContentVersion) {
    if (current === null) return;
    revertTarget = { type, id, version: item.version, current };
    revertOpen = true;
  }

  function onstale(message: string) {
    staleMessage = message;
    void query.refresh();
  }

  const comparable = (item: ContentVersion) => current !== null && (item.version !== current || previousVersion(current, item.kind) !== null);
</script>

<div class="history" data-testid={TID.panel}>
  {#if staleMessage}
    <Banner tone="warning" testid={TID.error} ondismiss={() => (staleMessage = null)}>{staleMessage}</Banner>
  {/if}
  {#if query.error && !list}
    <ErrorState title="Historique indisponible" message={historyReadFailure(query.error)} onretry={() => void query.refresh()} testid={TID.error} />
  {:else if !list}
    <div data-testid={TID.loading}><Skeleton variant="rows" rows={4} /></div>
  {:else if !list.items.length}
    <EmptyState title="Aucun historique" text="Aucune version n’est enregistrée pour cet élément." testid={TID.empty} />
  {:else}
    <ol>
      {#each list.items as item (item.version)}
        <li data-testid={TID.item(item.version)}>
          <div class="head">
            <strong>{item.label}</strong>
            {#if item.version === current}<Badge tone="info">Version actuelle</Badge>{/if}
            <span class="muted when tnum">{whenLabel(item.created_at)}</span>
          </div>
          <p class="who muted">{actorLabel(item)} · {viaLabel(item.via)}</p>
          {#if item.summary}<p class="summary" data-testid={TID.summary(item.version)}>{item.summary}</p>{/if}
          {#if item.reason}<p class="reason">Motif : {item.reason}</p>{/if}
          <div class="actions">
            {#if comparable(item)}
              <Button size="sm" variant="quiet" onclick={() => compare(item)} testid={TID.compare(item.version)}>Comparer</Button>
            {/if}
            {#if list.can_revert && item.version !== current}
              <Button size="sm" onclick={() => revert(item)} testid={TID.revert(item.version)}>Revenir à cette version</Button>
            {/if}
          </div>
        </li>
      {/each}
    </ol>
  {/if}
</div>

<DiffDialog bind:open={diffOpen} target={diffTarget} />
<RevertDialog bind:open={revertOpen} target={revertTarget} {onstale} />

<style>
  .history {
    display: grid;
    gap: var(--space-3);
  }
  ol {
    list-style: none;
    margin: 0;
    padding: 0;
    display: grid;
    gap: var(--space-3);
  }
  li {
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    display: grid;
    gap: var(--space-1);
  }
  .head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
  }
  .when {
    margin-left: auto;
    font: var(--text-sm);
  }
  .who {
    font: var(--text-sm);
  }
  .summary {
    font: var(--text-md);
    overflow-wrap: anywhere;
  }
  .reason {
    font: var(--text-sm);
  }
  .actions {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin-top: var(--space-1);
  }
  .actions:empty {
    display: none;
  }
  .muted {
    color: var(--text-muted);
  }
</style>
