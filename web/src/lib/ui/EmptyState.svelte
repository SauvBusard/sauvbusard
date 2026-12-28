<script lang="ts">
  import type { Component, Snippet } from 'svelte';
  import InboxIcon from '@lucide/svelte/icons/inbox';

  let {
    title,
    text,
    icon = InboxIcon,
    align = 'start',
    inset = false,
    heading = false,
    action,
    testid,
  }: {
    title: string;
    text?: string;
    icon?: Component;
    align?: 'start' | 'center';
    inset?: boolean;
    heading?: boolean;
    action?: Snippet;
    testid?: string;
  } = $props();

  const Icon = $derived(icon);
</script>

<div class={['empty', align, { inset }]} data-testid={testid}>
  <span class="icon"><Icon size={24} strokeWidth={1.5} aria-hidden="true" /></span>
  {#if heading}<h1 class="title" tabindex="-1">{title}</h1>{:else}<p class="title">{title}</p>{/if}
  {#if text}<p class="text">{text}</p>{/if}
  {#if action}<div class="action">{@render action()}</div>{/if}
</div>

<style>
  .empty {
    display: grid;
    gap: var(--space-1);
    justify-items: start;
    padding: var(--space-6) 0;
  }
  .center,
  .inset {
    padding-inline: var(--space-4);
  }
  .center {
    justify-items: center;
    text-align: center;
  }
  p,
  h1 {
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
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin-top: var(--space-2);
  }
</style>
