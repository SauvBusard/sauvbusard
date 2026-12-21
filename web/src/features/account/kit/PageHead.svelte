<script lang="ts">
  import type { Snippet } from 'svelte';
  import { formatInt } from '../../../lib/ui/format';

  let { title, count = null, lead, actions, children }: { title: string; count?: number | null; lead?: string; actions?: Snippet; children?: Snippet } = $props();
</script>

<header class="head">
  <div class="text">
    <h1 tabindex="-1">{title}{#if count !== null}<span class="count tnum">&nbsp;({formatInt(count)})</span>{/if}</h1>
    {#if lead}<p class="lead">{lead}</p>{:else if children}<p class="lead">{@render children()}</p>{/if}
  </div>
  {#if actions}<div class="actions">{@render actions()}</div>{/if}
</header>

<style>
  .head {
    display: flex;
    align-items: flex-end;
    justify-content: space-between;
    gap: var(--space-4);
    flex-wrap: wrap;
  }
  .text {
    flex: 1 1 24rem;
    min-width: 0;
  }
  .count {
    font-weight: 400;
    color: var(--text-muted);
  }
  .lead {
    margin-top: var(--space-1);
    max-width: 72ch;
    color: var(--text-muted);
    font: var(--text-md);
  }
  .actions {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
</style>
