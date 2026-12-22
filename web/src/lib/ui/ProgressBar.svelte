<script lang="ts">
  import { formatPercent } from './format';

  let {
    label,
    value = 0,
    max = 100,
    indeterminate = false,
    showValue = false,
    testid,
  }: {
    label: string;
    value?: number;
    max?: number;
    indeterminate?: boolean;
    showValue?: boolean;
    testid?: string;
  } = $props();

  const ratio = $derived(max > 0 ? Math.min(1, Math.max(0, value / max)) : 0);
</script>

<div class="progress" data-testid={testid}>
  <div
    class={['bar', { indeterminate }]}
    role="progressbar"
    aria-label={label}
    aria-valuemin={0}
    aria-valuemax={max}
    aria-valuenow={indeterminate ? undefined : value}
  >
    {#if !indeterminate}<span class="fill" style:width="{ratio * 100}%"></span>{/if}
  </div>
  {#if showValue && !indeterminate}<span class="value tnum">{formatPercent(ratio)}</span>{/if}
</div>

<style>
  .progress {
    display: flex;
    align-items: center;
    gap: var(--space-2);
  }
  .bar {
    flex: 1;
    height: 6px;
    border-radius: var(--radius-pill);
    background: var(--surface-muted);
    box-shadow: inset 0 0 0 1px var(--border);
    overflow: hidden;
  }
  .fill {
    display: block;
    height: 100%;
    background: var(--primary-fill);
    transition: width var(--dur-panel) var(--ease);
  }
  .indeterminate {
    background: repeating-linear-gradient(
      45deg,
      var(--primary-fill) 0 6px,
      var(--surface-muted) 6px 12px
    );
  }
  .value {
    flex: none;
    min-width: 4ch;
    text-align: right;
    font: var(--text-xs);
    color: var(--text-muted);
  }
</style>
