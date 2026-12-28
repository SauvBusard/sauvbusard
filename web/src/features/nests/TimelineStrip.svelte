<script lang="ts">
  import { formatDate } from '../../lib/ui/format';
  import type { TimelineEvent } from './lifecycle';
  import { TID } from './testids';

  let { events, onvisit, compact = false, testid = TID.timeline }: { events: TimelineEvent[]; onvisit?: (id: string) => void; compact?: boolean; testid?: string } = $props();

  let focused = $state<number | null>(null);
  const shown = $derived(focused === null ? null : events[focused]);
</script>

<div class={['wrap', compact && 'compact']}>
  {#if events.length === 0}
    <p class="empty muted">Aucune date renseignée pour ce nid.</p>
  {:else}
    <ol class="strip" aria-label="Chronologie du nid" data-testid={testid}>
      {#each events as ev, i (ev.key)}
        <li class={['item', ev.tone, ev.kind]}>
          <button
            type="button"
            class="point"
            data-testid={TID.timelineEvent(i)}
            aria-label="{formatDate(ev.date)}, {ev.title}{ev.detail ? `, ${ev.detail}` : ''}"
            onfocus={() => (focused = i)}
            onmouseenter={() => (focused = i)}
            onmouseleave={() => (focused = null)}
            onblur={() => (focused = null)}
            onclick={() => ev.visitId && onvisit?.(ev.visitId)}
          >
            <span class="dot" aria-hidden="true"></span>
          </button>
          <span class="date tnum">{formatDate(ev.date)}</span>
          <span class="title">{ev.title}</span>
          {#if ev.detail}<span class="detail">{ev.detail}</span>{/if}
        </li>
      {/each}
    </ol>
    <p class="live" aria-hidden="true" hidden={compact}>
      {#if shown}<strong>{shown.title}</strong> · {formatDate(shown.date)}{shown.detail ? ` · ${shown.detail}` : ''}{/if}
    </p>
  {/if}
</div>

<style>
  .wrap {
    display: grid;
    gap: var(--space-1);
  }
  .compact .strip {
    --step: 92px;
  }
  .empty {
    font: var(--text-sm);
  }
  .strip {
    --step: 116px;
    position: relative;
    display: flex;
    margin: 0;
    padding: var(--space-2) 0 var(--space-2);
    list-style: none;
    overflow-x: auto;
  }
  .strip::before {
    content: '';
    position: absolute;
    left: 0;
    right: 0;
    top: 22px;
    height: 2px;
    background: var(--border);
    min-width: calc(var(--step) * 8);
  }
  .item {
    --tone: var(--text-muted);
    position: relative;
    flex: 1 0 var(--step);
    display: grid;
    justify-items: start;
    align-content: start;
    gap: 1px;
    padding: 0 var(--space-2) 0 0;
    min-width: var(--step);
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
  .point {
    position: relative;
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    margin-bottom: var(--space-1);
    padding: 0;
    border: 0;
    border-radius: 50%;
    background: transparent;
  }
  .point:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
  }
  .dot {
    width: 12px;
    height: 12px;
    border: 2px solid var(--tone);
    border-radius: 50%;
    background: var(--surface);
  }
  .visit .dot {
    background: var(--tone);
    width: 10px;
    height: 10px;
    border-radius: 2px;
  }
  .status .dot {
    transform: rotate(45deg);
    border-radius: 2px;
  }
  .date {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .title {
    font: var(--text-sm);
    font-weight: 500;
  }
  .detail {
    font: var(--text-xs);
    color: var(--text-muted);
    max-width: calc(var(--step) - var(--space-2));
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .live {
    min-height: 1.25rem;
    font: var(--text-sm);
    color: var(--text-muted);
  }
</style>
