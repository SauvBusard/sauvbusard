<script lang="ts">
  import { useQuery } from '../../lib/data';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { getVersion, versionsKey } from './api';
  import { diffTitle, historyReadFailure } from './format';
  import { TID } from './testids';
  import type { DiffTarget } from './types';

  let { open = $bindable(false), target }: { open?: boolean; target: DiffTarget | null } = $props();

  const query = useQuery(
    () => (open && target && !target.preloaded ? `${versionsKey(target.type, target.id)}/${target.to}?compare_to=${target.from}` : null),
    (signal) => getVersion(target!.type, target!.id, target!.to, target!.from, signal),
  );

  const changes = $derived(target?.preloaded ?? query.data?.changes ?? null);
</script>

<Dialog bind:open title={target ? diffTitle(target.from, target.current, target.to) : 'Comparer'} width={640} testid={TID.diffDialog}>
  {#if query.error && !changes}
    <ErrorState title="Comparaison indisponible" message={historyReadFailure(query.error)} onretry={() => void query.refresh()} />
  {:else if !changes}
    <Skeleton variant="rows" rows={4} />
  {:else if !changes.length}
    <p class="muted">Aucun champ saisi ne diffère entre ces deux versions.</p>
  {:else}
    <table>
      <thead>
        <tr><th scope="col">Champ</th><th scope="col">Avant</th><th scope="col">Après</th></tr>
      </thead>
      <tbody>
        {#each changes as change (change.field)}
          <tr data-testid={TID.diffRow(change.field)}>
            <th scope="row">{change.label}</th>
            <td>{change.before_text}</td>
            <td>{change.after_text}</td>
          </tr>
        {/each}
      </tbody>
    </table>
  {/if}
  {#snippet footer()}
    <Button onclick={() => (open = false)} testid={TID.diffClose} data-autofocus>Fermer</Button>
  {/snippet}
</Dialog>

<style>
  table {
    width: 100%;
    border-collapse: collapse;
    font: var(--text-md);
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    text-align: left;
    vertical-align: top;
    overflow-wrap: anywhere;
  }
  thead th {
    font: var(--text-xs);
    font-weight: 600;
    color: var(--text-muted);
    text-transform: uppercase;
    letter-spacing: 0.04em;
  }
  tbody th {
    font-weight: 500;
    white-space: nowrap;
  }
  .muted {
    color: var(--text-muted);
  }
</style>
