<script lang="ts">
  import type { Snippet } from 'svelte';
  import { onMount } from 'svelte';
  import ErrorState from '../ui/ErrorState.svelte';
  import Skeleton from '../ui/Skeleton.svelte';
  import { reloadSnapshot, ensureSnapshot, snapshot } from './snapshot.svelte';
  import { initScope } from './scope.svelte';

  let { children }: { children: Snippet } = $props();

  onMount(() => {
    ensureSnapshot().then(initScope);
  });

  function retry() {
    void reloadSnapshot().then(initScope);
  }
</script>

{#if snapshot.status === 'error'}
  <ErrorState
    title="Données indisponibles"
    message={`Le snapshot public n'a pas pu être chargé depuis ${snapshot.baseUrl}. ${snapshot.error}`}
    onretry={retry}
    testid="app.error"
  />
{:else if snapshot.status !== 'ready'}
  <div class="loading" role="status" aria-live="polite" data-testid="app.loading">
    <span class="sr-only">Chargement des données…</span>
    <Skeleton variant="line" width="260px" />
    <div class="tiles">
      {#each Array(6) as _, i (i)}<Skeleton variant="block" height="92px" />{/each}
    </div>
    <div class="charts">
      <Skeleton variant="block" height="280px" />
      <Skeleton variant="block" height="280px" />
    </div>
    <p class="muted">Chargement de DuckDB et du snapshot public…</p>
  </div>
{:else}
  {@render children()}
{/if}

<style>
  .loading {
    display: grid;
    gap: var(--space-4);
  }
  .tiles {
    display: grid;
    grid-template-columns: repeat(6, minmax(0, 1fr));
    gap: var(--space-3);
  }
  .charts {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-4);
  }
</style>
