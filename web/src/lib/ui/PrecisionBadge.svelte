<script lang="ts">
  import CrosshairIcon from '@lucide/svelte/icons/crosshair';
  import { NBSP } from './format';

  let {
    precision,
    gridKm = 5,
    testid,
  }: {
    precision: 'exact' | 'blurred';
    gridKm?: number;
    testid?: string;
  } = $props();
</script>

<span class={['badge', precision]} data-testid={testid}>
  {#if precision === 'exact'}
    <CrosshairIcon size={12} strokeWidth={2} aria-hidden="true" />Exact
  {:else}
    Floutée (maille {gridKm}{NBSP}km)
  {/if}
</span>

<style>
  .badge {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    height: 20px;
    padding: 0 var(--space-2);
    border-radius: var(--radius-control);
    font: var(--text-xs);
    font-weight: 500;
    white-space: nowrap;
  }
  .exact {
    background: color-mix(in srgb, var(--primary) 14%, var(--surface));
    color: var(--primary);
  }
  .blurred {
    background: repeating-linear-gradient(
      45deg,
      var(--surface-muted) 0 4px,
      color-mix(in srgb, var(--text-muted) 22%, var(--surface-muted)) 4px 5px
    );
    color: var(--text);
    box-shadow: inset 0 0 0 1px var(--control-border);
  }
</style>
