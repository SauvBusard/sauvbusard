<script lang="ts">
  import ArrowDownIcon from '@lucide/svelte/icons/arrow-down';
  import ArrowUpIcon from '@lucide/svelte/icons/arrow-up';
  import MinusIcon from '@lucide/svelte/icons/minus';
  import { formatInt } from './format';
  import Skeleton from './Skeleton.svelte';

  let {
    label,
    value,
    delta,
    trend = 'flat',
    deltaTone = 'neutral',
    interval,
    n,
    size = 'default',
    loading = false,
    intervalHint,
    testid,
  }: {
    label: string;
    value: string;
    delta?: string;
    trend?: 'up' | 'down' | 'flat';
    deltaTone?: 'good' | 'bad' | 'neutral';
    interval?: string;
    n?: number;
    size?: 'default' | 'headline';
    loading?: boolean;
    intervalHint?: string;
    testid?: string;
  } = $props();

  const Arrow = $derived(trend === 'up' ? ArrowUpIcon : trend === 'down' ? ArrowDownIcon : MinusIcon);
</script>

<div class={['tile', size]} data-testid={testid} aria-busy={loading}>
  <p class="label">{label}</p>
  {#if loading}
    <Skeleton variant="line" height="28px" width="60%" label={`Chargement : ${label}`} />
  {:else}
  <p class="value tnum">{value}</p>
  {#if delta}
    <p class={['delta tnum', deltaTone]}>
      <Arrow size={14} strokeWidth={2} aria-hidden="true" />{delta}
    </p>
  {/if}
  {#if interval || n !== undefined}
    <p class="meta tnum">
      {#if interval}<span title={intervalHint}>{interval}</span>{/if}
      {#if n !== undefined}<span>n = {formatInt(n)}</span>{/if}
    </p>
  {/if}
  {/if}
</div>

<style>
  .tile {
    display: grid;
    gap: var(--space-1);
    align-content: start;
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .headline {
    padding: var(--space-6) var(--space-4);
  }
  .headline .label {
    font: var(--text-md);
    font-weight: 500;
    color: var(--text);
  }
  .headline .value {
    font: 600 2.5rem/1.1 var(--font-sans);
  }
  p {
    margin: 0;
  }
  .label {
    font: var(--text-sm);
    font-weight: 500;
    color: var(--text-muted);
  }
  .value {
    font: var(--title-lg);
    color: var(--text);
  }
  .delta {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    font: var(--text-sm);
    font-weight: 500;
    color: var(--text-muted);
  }
  .good {
    color: var(--primary);
  }
  .bad {
    color: var(--danger);
  }
  .meta {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-1) var(--space-3);
    font: var(--text-xs);
    color: var(--text-muted);
  }
</style>
