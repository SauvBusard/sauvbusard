<script lang="ts">
  let {
    variant = 'line',
    rows = 3,
    width,
    height,
    label = 'Chargement en cours',
    testid,
  }: {
    variant?: 'line' | 'block' | 'rows';
    rows?: number;
    width?: string;
    height?: string;
    label?: string;
    testid?: string;
  } = $props();
</script>

<div class="skeleton" role="status" data-testid={testid}>
  <span class="sr-only">{label}</span>
  {#if variant === 'rows'}
    {#each { length: rows } as _, i (i)}
      <span class="line" style:width={i === rows - 1 ? '60%' : '100%'} aria-hidden="true"></span>
    {/each}
  {:else if variant === 'block'}
    <span class="block" style:width={width ?? '100%'} style:height={height ?? '120px'} aria-hidden="true"></span>
  {:else}
    <span class="line" style:width={width ?? '100%'} style:height aria-hidden="true"></span>
  {/if}
</div>

<style>
  .skeleton {
    display: grid;
    gap: var(--space-2);
  }
  .line,
  .block {
    display: block;
    background: var(--surface-muted);
    box-shadow: inset 0 0 0 1px var(--border);
  }
  .line {
    height: 12px;
    border-radius: var(--radius-control);
  }
  .block {
    border-radius: var(--radius-card);
  }
</style>
