<script lang="ts">
  import type { Component } from 'svelte';
  import type { HTMLButtonAttributes } from 'svelte/elements';
  import Tooltip from './Tooltip.svelte';

  let {
    icon,
    label,
    shortcut,
    size = 'md',
    pressed,
    testid,
    tooltip = 'bottom',
    ...rest
  }: HTMLButtonAttributes & {
    icon: Component;
    label: string;
    shortcut?: string;
    size?: 'sm' | 'md';
    pressed?: boolean;
    testid?: string;
    tooltip?: 'top' | 'bottom' | 'right' | 'left' | false;
  } = $props();
  const Icon = $derived(icon);
</script>

{#snippet button()}
  <button type="button" class="icon-btn {size}" aria-label={label} aria-pressed={pressed} data-testid={testid} {...rest}>
    <Icon size={size === 'sm' ? 16 : 18} strokeWidth={1.75} aria-hidden="true" />
  </button>
{/snippet}

{#if tooltip}
  <Tooltip text={label} {shortcut} placement={tooltip}>{@render button()}</Tooltip>
{:else}
  {@render button()}
{/if}

<style>
  .icon-btn {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: var(--control-h);
    height: var(--control-h);
    padding: 0;
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text-muted);
    transition:
      background-color var(--dur-fast) var(--ease),
      color var(--dur-fast) var(--ease);
  }
  .sm {
    width: var(--control-h-sm);
    height: var(--control-h-sm);
  }
  .icon-btn:hover:not(:disabled) {
    background: var(--hover);
    color: var(--text);
  }
  .icon-btn:active:not(:disabled),
  .icon-btn[aria-pressed='true'] {
    background: var(--pressed);
    color: var(--text);
  }
  .icon-btn:disabled {
    color: var(--text-disabled);
  }
</style>
