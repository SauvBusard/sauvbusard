<script lang="ts">
  import type { Component, Snippet } from 'svelte';

  let {
    tone = 'neutral',
    icon,
    testid,
    children,
  }: {
    tone?: 'neutral' | 'info' | 'success' | 'warning' | 'danger' | 'accent';
    icon?: Component;
    testid?: string;
    children: Snippet;
  } = $props();

  const Icon = $derived(icon);
</script>

<span class={['badge', tone]} data-testid={testid}>
  {#if Icon}<Icon size={12} strokeWidth={2} aria-hidden="true" />{/if}
  {@render children()}
</span>

<style>
  .badge {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    height: 20px;
    padding: 0 var(--space-2);
    border-radius: var(--radius-pill);
    font: var(--text-xs);
    font-weight: 500;
    white-space: nowrap;
  }
  .badge :global(svg) {
    flex: none;
  }
  .neutral {
    background: var(--surface-muted);
    color: var(--text-muted);
    box-shadow: inset 0 0 0 1px var(--border);
  }
  .info {
    background: var(--info-surface);
    color: var(--info);
  }
  .success {
    background: color-mix(in srgb, var(--primary) 14%, var(--surface));
    color: var(--primary);
  }
  .warning {
    background: var(--warning-surface);
    color: var(--warning-text);
  }
  .danger {
    background: var(--danger-surface);
    color: var(--danger);
  }
  .accent {
    background: var(--accent);
    color: var(--on-accent);
  }
</style>
