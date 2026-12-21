<script lang="ts">
  import type { Component, Snippet } from 'svelte';
  import type { HTMLButtonAttributes } from 'svelte/elements';

  type Variant = 'primary' | 'secondary' | 'quiet' | 'danger';

  let {
    variant = 'secondary',
    size = 'md',
    loading = false,
    icon,
    iconEnd,
    href,
    testid,
    type = 'button',
    disabled = false,
    full = false,
    children,
    ...rest
  }: HTMLButtonAttributes & {
    variant?: Variant;
    size?: 'sm' | 'md';
    loading?: boolean;
    icon?: Component;
    iconEnd?: Component;
    href?: string;
    testid?: string;
    full?: boolean;
    children?: Snippet;
  } = $props();
  const Icon = $derived(icon);
  const IconEnd = $derived(iconEnd);
</script>

{#snippet body()}
  {#if Icon}<Icon size={16} strokeWidth={1.75} aria-hidden="true" />{/if}
  <span class="label">{@render children?.()}</span>
  {#if IconEnd}<IconEnd size={16} strokeWidth={1.75} aria-hidden="true" />{/if}
  {#if loading}<span class="dots" aria-hidden="true"><i></i><i></i><i></i></span>{/if}
{/snippet}

{#if href && !disabled}
  <a class={["btn", variant, size, { full }]} {href} data-testid={testid}>{@render body()}</a>
{:else}
  <button
    class={["btn", variant, size, { loading, full }]}
    {type}
    disabled={disabled || loading}
    aria-busy={loading || undefined}
    data-testid={testid}
    {...rest}>{@render body()}</button
  >
{/if}

<style>
  .btn {
    position: relative;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    gap: var(--space-2);
    height: var(--control-h);
    padding: 0 var(--space-3);
    border: 1px solid transparent;
    border-radius: var(--radius-control);
    font: var(--text-md);
    font-weight: 500;
    white-space: nowrap;
    text-decoration: none;
    transition:
      background-color var(--dur-fast) var(--ease),
      border-color var(--dur-fast) var(--ease),
      color var(--dur-fast) var(--ease);
    user-select: none;
  }
  .sm {
    height: var(--control-h-sm);
    padding: 0 var(--space-2);
    font: var(--text-sm);
    font-weight: 500;
    gap: var(--space-1);
  }
  .full {
    width: 100%;
  }
  .primary {
    background: var(--primary-fill);
    color: var(--on-primary);
  }
  .primary:hover:not(:disabled) {
    background: var(--primary-fill-hover);
  }
  .secondary {
    background: var(--surface);
    border-color: var(--control-border);
    color: var(--text);
  }
  .secondary:hover:not(:disabled) {
    background: var(--surface-muted);
  }
  .quiet {
    background: transparent;
    color: var(--primary);
  }
  .quiet:hover:not(:disabled) {
    background: var(--hover);
  }
  .danger {
    background: var(--danger);
    color: var(--on-danger);
  }
  .danger:hover:not(:disabled) {
    background: color-mix(in srgb, var(--danger) 88%, var(--text));
  }
  .btn:active:not(:disabled) {
    box-shadow: inset 0 0 0 100px var(--pressed);
  }
  .btn:disabled:not(.loading) {
    background: var(--surface-muted);
    border-color: var(--border);
    color: var(--text-disabled);
  }
  .quiet:disabled:not(.loading) {
    background: transparent;
  }
  .loading {
    cursor: progress;
  }
  .loading .label,
  .loading :global(svg) {
    visibility: hidden;
  }
  .dots {
    position: absolute;
    inset: 0;
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 4px;
  }
  .dots i {
    width: 5px;
    height: 5px;
    border-radius: 50%;
    background: currentColor;
  }
  .dots i:nth-child(2) {
    opacity: 0.7;
  }
  .dots i:nth-child(3) {
    opacity: 0.4;
  }
</style>
