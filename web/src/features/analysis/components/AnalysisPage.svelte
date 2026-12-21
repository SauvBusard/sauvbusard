<script lang="ts">
  import type { Snippet } from 'svelte';
  import { onMount } from 'svelte';
  import SnapshotBadge from '../../../lib/opendata/SnapshotBadge.svelte';
  import { ensureScopeUrl } from '../../../lib/opendata/scope.svelte';
  import CrossChips from './CrossChips.svelte';
  import FilterBar from './FilterBar.svelte';

  let {
    title,
    lead,
    showYear = true,
    cross = true,
    children,
    testid = 'analysis.screen',
  }: {
    title: string;
    lead?: string;
    showYear?: boolean;
    cross?: boolean;
    children: Snippet;
    testid?: string;
  } = $props();

  onMount(ensureScopeUrl);
</script>

<section class="page" data-testid={testid}>
  <header>
    <div class="titles">
      <h1 tabindex="-1">{title}</h1>
      {#if lead}<p class="lead">{lead}</p>{/if}
    </div>
    <SnapshotBadge />
  </header>
  <FilterBar {showYear} />
  {#if cross}<CrossChips />{/if}
  {@render children()}
</section>

<style>
  .page {
    display: grid;
    gap: var(--space-4);
    min-width: 0;
  }
  header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-4);
  }
  .titles {
    flex: 1;
    display: grid;
    gap: var(--space-1);
    min-width: 0;
  }
  .lead {
    max-width: 80ch;
    color: var(--text-muted);
    font: var(--text-md);
  }
</style>
