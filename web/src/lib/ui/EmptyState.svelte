<script lang="ts">
  import type { Component, Snippet } from 'svelte';
  import InboxIcon from '@lucide/svelte/icons/inbox';

  let {
    title,
    text,
    icon = InboxIcon,
    align = 'start',
    action,
    testid,
  }: {
    title: string;
    text?: string;
    icon?: Component;
    align?: 'start' | 'center';
    action?: Snippet;
    testid?: string;
  } = $props();

  const Icon = $derived(icon);
</script>

<div class={['empty', align]} data-testid={testid}>
  <span class="icon"><Icon size={24} strokeWidth={1.5} aria-hidden="true" /></span>
  <p class="title">{title}</p>
  {#if text}<p class="text">{text}</p>{/if}
  {#if action}<div class="action">{@render action()}</div>{/if}
</div>

<style>
  .empty {
    display: grid;
    gap: var(--space-1);
    justify-items: start;
    padding: var(--space-6) var(--space-4);
  }
  .center {
    justify-items: center;
    text-align: center;
  }
  p {
    margin: 0;
  }
  .icon {
    display: flex;
    margin-bottom: var(--space-1);
    color: var(--text-muted);
  }
  .title {
    font: var(--title-sm);
    font-size: 0.9375rem;
  }
  .text {
    max-width: 48ch;
    font: var(--text-md);
    color: var(--text-muted);
  }
  .action {
    margin-top: var(--space-2);
  }
</style>
