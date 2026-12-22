<script lang="ts">
  import type { Component, Snippet } from 'svelte';

  let {
    icon: Icon,
    tone = 'warning',
    testid,
    children,
  }: { icon: Component<{ size?: number; strokeWidth?: number; 'aria-hidden'?: 'true' }>; tone?: 'warning' | 'info'; testid: string; children: Snippet } = $props();
</script>

<section class="gate" data-testid={testid}>
  <div class={['icon', tone]}><Icon size={20} strokeWidth={1.75} aria-hidden="true" /></div>
  <div class="body">{@render children()}</div>
</section>

<style>
  .gate {
    display: flex;
    gap: var(--space-4);
    width: min(720px, 100%);
    margin: var(--space-12) auto 0;
    padding: var(--space-6);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    box-shadow: var(--shadow-1);
  }
  .icon {
    display: grid;
    place-items: center;
    flex: none;
    width: 40px;
    height: 40px;
    border-radius: 50%;
  }
  .icon.warning {
    background: var(--warning-surface);
    color: var(--warning-text);
  }
  .icon.info {
    background: var(--info-surface);
    color: var(--info);
  }
  .body {
    display: grid;
    gap: var(--space-3);
    min-width: 0;
  }
  .body :global(h1) {
    font: var(--title-md);
  }
  .body :global(.actions) {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .body :global(.small) {
    font: var(--text-sm);
  }
</style>
