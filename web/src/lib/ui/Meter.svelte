<script lang="ts">
  import { formatNumber } from './format';

  let {
    label,
    value,
    min = 0,
    max = 100,
    high,
    text,
    testid,
  }: {
    label: string;
    value: number;
    min?: number;
    max?: number;
    high?: number;
    text?: string;
    testid?: string;
  } = $props();

  const ratio = $derived(max > min ? Math.min(1, Math.max(0, (value - min) / (max - min))) : 0);
  const warn = $derived(high !== undefined && value > high);
  const shown = $derived(text ?? formatNumber(value, 1));
</script>

<div class={['meter', { warn }]} data-testid={testid}>
  <div class="head">
    <span class="label">{label}</span>
    <span class="value tnum">{shown}</span>
  </div>
  <div
    class="bar"
    role="meter"
    aria-label={label}
    aria-valuemin={min}
    aria-valuemax={max}
    aria-valuenow={value}
    aria-valuetext={shown}
  >
    <span class="fill" style:width="{ratio * 100}%"></span>
  </div>
</div>

<style>
  .meter {
    display: grid;
    gap: var(--space-1);
  }
  .head {
    display: flex;
    justify-content: space-between;
    gap: var(--space-2);
    font: var(--text-sm);
  }
  .label {
    font-weight: 500;
  }
  .value {
    color: var(--text-muted);
  }
  .warn .value {
    color: var(--warning-text);
    font-weight: 500;
  }
  .bar {
    height: 6px;
    border-radius: var(--radius-pill);
    background: var(--surface-muted);
    box-shadow: inset 0 0 0 1px var(--border);
    overflow: hidden;
  }
  .fill {
    display: block;
    height: 100%;
    border-radius: var(--radius-pill);
    background: var(--primary-fill);
  }
  .warn .fill {
    background: var(--warning);
  }
</style>
