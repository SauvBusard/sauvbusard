<script lang="ts">
  import { formatDate } from './format';

  type Item = { date: string; title: string; detail?: string; tone?: 'neutral' | 'info' | 'success' | 'warning' | 'danger' };

  let {
    items,
    label,
    testid,
  }: {
    items: Item[];
    label?: string;
    testid?: string;
  } = $props();
</script>

<ol class="timeline" aria-label={label} data-testid={testid}>
  {#each items as item, i (i)}
    <li class={['item', item.tone ?? 'neutral']}>
      <span class="point" aria-hidden="true"></span>
      <button
        type="button"
        class="entry"
        tabindex="0"
        aria-label="{formatDate(item.date)}, {item.title}{item.detail ? `, ${item.detail}` : ''}"
      >
        <time class="date tnum" datetime={item.date}>{formatDate(item.date)}</time>
        <span class="title">{item.title}</span>
        {#if item.detail}<span class="detail">{item.detail}</span>{/if}
      </button>
    </li>
  {/each}
</ol>

<style>
  .timeline {
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .item {
    position: relative;
    padding: 0 0 var(--space-4) var(--space-6);
    --tone: var(--text-muted);
  }
  .item::before {
    content: '';
    position: absolute;
    left: 5px;
    top: 14px;
    bottom: -2px;
    width: 1px;
    background: var(--border);
  }
  .item:last-child::before {
    display: none;
  }
  .entry {
    display: grid;
    gap: 1px;
    width: 100%;
    padding: 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: inherit;
    text-align: left;
    cursor: default;
  }
  .entry:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
  }
  .point {
    position: absolute;
    left: 0;
    top: 4px;
    width: 11px;
    height: 11px;
    border: 2px solid var(--tone);
    border-radius: 50%;
    background: var(--surface);
  }
  .info {
    --tone: var(--info);
  }
  .success {
    --tone: var(--primary);
  }
  .warning {
    --tone: var(--warning);
  }
  .danger {
    --tone: var(--danger);
  }
  .date {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .title {
    font: var(--text-md);
    font-weight: 500;
  }
  .detail {
    font: var(--text-sm);
    color: var(--text-muted);
  }
</style>
