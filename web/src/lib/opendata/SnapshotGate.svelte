<script lang="ts">
  import type { Snippet } from 'svelte';
  import { onMount } from 'svelte';
  import '../../styles/legacy.css';
  import { initFilters } from './filters.svelte';
  import { ensureSnapshot, snapshot } from './snapshot.svelte';

  let { children }: { children: Snippet } = $props();

  onMount(() => {
    ensureSnapshot().then(initFilters);
  });
</script>

<div class="legacy">
  {#if snapshot.status === 'error'}
    <div class="card" role="alert" data-testid="app.error">
      <h1>Données indisponibles</h1>
      <p class="error">{snapshot.error}</p>
      <p class="muted">Le snapshot public n'a pas pu être chargé depuis {snapshot.baseUrl}.</p>
    </div>
  {:else if snapshot.status !== 'ready'}
    <p class="muted" role="status" data-testid="app.loading">Chargement des données…</p>
  {:else}
    {@render children()}
  {/if}
</div>
