<script lang="ts">
  import { formatKeys } from './keys';

  let { keys }: { keys: string } = $props();
  const parts = $derived(formatKeys(keys));
</script>

<span class="kbd" aria-label={parts.label}>
  {#each parts.keys as key, i (i)}{#if parts.sequence && i > 0}<span class="then" aria-hidden="true">puis</span>{/if}<kbd
      aria-hidden="true">{key}</kbd
    >{/each}
</span>

<style>
  .kbd {
    display: inline-flex;
    align-items: center;
    gap: 2px;
    white-space: nowrap;
  }
  kbd {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    min-width: 20px;
    height: 20px;
    padding: 0 var(--space-1);
    border: 1px solid var(--border);
    border-bottom-width: 2px;
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text-muted);
    font: 500 0.6875rem/1 var(--font-sans);
  }
  .then {
    margin: 0 2px;
    font: var(--text-xs);
    color: var(--text-muted);
  }
</style>
