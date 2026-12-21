<script lang="ts">
  import { formatInt } from './format';

  let {
    count,
    label,
    testid,
  }: {
    count: number;
    label?: string;
    testid?: string;
  } = $props();

  const text = $derived(count > 99 ? '99+' : formatInt(count));
</script>

<span class="pill tnum" data-testid={testid}>
  <span aria-hidden="true">{text}</span>
  <span class="sr-only">{label ?? text}</span>
</span>

<style>
  .pill {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    min-width: 18px;
    height: 18px;
    padding: 0 5px;
    border-radius: var(--radius-pill);
    background: var(--accent);
    color: var(--on-accent);
    font: var(--text-xs);
    font-size: 0.6875rem;
    font-weight: 600;
    line-height: 1;
  }
</style>
