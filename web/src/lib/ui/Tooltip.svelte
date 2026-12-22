<script lang="ts">
  import type { Snippet } from 'svelte';
  import Kbd from './Kbd.svelte';

  let {
    text,
    shortcut,
    placement = 'bottom',
    children,
  }: { text: string; shortcut?: string; placement?: 'top' | 'bottom' | 'right' | 'left'; children: Snippet } = $props();

  const id = $props.id();
  let open = $state(false);
  let timer: ReturnType<typeof setTimeout> | null = null;

  function show(delay: number) {
    if (timer) clearTimeout(timer);
    timer = setTimeout(() => (open = true), delay);
  }
  function hide() {
    if (timer) clearTimeout(timer);
    timer = null;
    open = false;
  }
</script>

<span
  class="anchor"
  role="presentation"
  onpointerenter={() => show(500)}
  onpointerleave={hide}
  onfocusin={(e) => {
    if ((e.target as HTMLElement).matches(':focus-visible')) show(0);
  }}
  onfocusout={hide}
  onkeydown={(e) => {
    if (e.key === 'Escape' && open) {
      e.stopPropagation();
      hide();
    }
  }}
  aria-describedby={open ? id : undefined}
>
  {@render children()}
  {#if open}
    <span class="tip {placement}" role="tooltip" {id}>
      {text}{#if shortcut}<Kbd keys={shortcut} />{/if}
    </span>
  {/if}
</span>

<style>
  .anchor {
    position: relative;
    display: inline-flex;
  }
  .tip {
    position: absolute;
    z-index: 60;
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    padding: var(--space-1) var(--space-2);
    border-radius: var(--radius-control);
    background: var(--text);
    color: var(--canvas);
    font: var(--text-xs);
    font-weight: 500;
    white-space: nowrap;
    pointer-events: none;
    box-shadow: var(--shadow-2);
  }
  .tip :global(kbd) {
    background: transparent;
    color: inherit;
    border-color: color-mix(in srgb, var(--canvas) 40%, transparent);
  }
  .bottom {
    top: calc(100% + 6px);
    left: 50%;
    transform: translateX(-50%);
  }
  .top {
    bottom: calc(100% + 6px);
    left: 50%;
    transform: translateX(-50%);
  }
  .right {
    left: calc(100% + 8px);
    top: 50%;
    transform: translateY(-50%);
  }
  .left {
    right: calc(100% + 8px);
    top: 50%;
    transform: translateY(-50%);
  }
</style>
