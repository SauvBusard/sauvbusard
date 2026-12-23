<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    open = $bindable(false),
    align = 'start',
    side = 'bottom',
    label,
    trigger,
    children,
    width,
    fixed = false,
    testid,
  }: {
    open?: boolean;
    align?: 'start' | 'end';
    side?: 'bottom' | 'top' | 'right';
    label: string;
    trigger: Snippet<[{ toggle: () => void; expanded: boolean; controls: string }]>;
    children: Snippet<[{ close: () => void }]>;
    width?: number;
    fixed?: boolean;
    testid?: string;
  } = $props();

  const id = $props.id();
  let root = $state<HTMLElement>();

  function close(restore = true) {
    open = false;
    if (restore) root?.querySelector<HTMLElement>('[aria-controls]')?.focus();
  }
  let place = $state('');

  function toggle() {
    if (!open && fixed && root) {
      const rect = root.getBoundingClientRect();
      const span = Math.min(width ?? 340, window.innerWidth - 16);
      const left = Math.max(8, Math.min(rect.left, window.innerWidth - span - 8));
      const below = window.innerHeight - rect.bottom;
      place = below < 260 && rect.top > below ? `left:${left}px;bottom:${window.innerHeight - rect.top + 4}px;` : `left:${left}px;top:${rect.bottom + 4}px;`;
    }
    open = !open;
  }

  $effect(() => {
    if (!open) return;
    const onDown = (e: PointerEvent) => {
      if (root && !root.contains(e.target as Node)) close(false);
    };
    const openedAt = performance.now();
    const onMove = (e: Event) => {
      if (performance.now() - openedAt < 300) return;
      if (!(e.target instanceof Node && root?.contains(e.target))) close(false);
    };
    document.addEventListener('pointerdown', onDown, true);
    if (fixed) {
      window.addEventListener('scroll', onMove, true);
      window.addEventListener('resize', onMove);
    }
    return () => {
      document.removeEventListener('pointerdown', onDown, true);
      window.removeEventListener('scroll', onMove, true);
      window.removeEventListener('resize', onMove);
    };
  });
</script>

<div
  class="popover-root"
  bind:this={root}
  role="presentation"
  onkeydown={(e) => {
    if (e.key === 'Escape' && open) {
      e.stopPropagation();
      close();
    }
  }}
  onfocusout={(e) => {
    if (open && root && e.relatedTarget instanceof Node && !root.contains(e.relatedTarget)) close(false);
  }}
>
  {@render trigger({ toggle, expanded: open, controls: id })}
  {#if open}
    <div class={['popover', align, side, { fixed }]} {id} role="dialog" aria-label={label} style={fixed ? place : undefined} style:width={width ? `${width}px` : undefined} data-testid={testid}>
      {@render children({ close: () => close() })}
    </div>
  {/if}
</div>

<style>
  .popover-root {
    position: relative;
    display: inline-flex;
  }
  .popover {
    position: absolute;
    z-index: 50;
    min-width: 200px;
    padding: var(--space-1);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
    animation: pop var(--dur-panel) var(--ease);
  }
  .popover.fixed {
    position: fixed;
    inset: auto;
  }
  .bottom {
    top: calc(100% + 4px);
  }
  .top {
    bottom: calc(100% + 4px);
  }
  .right {
    left: calc(100% + 4px);
    bottom: 0;
  }
  .bottom.start,
  .top.start {
    left: 0;
  }
  .bottom.end,
  .top.end {
    right: 0;
  }
  @keyframes pop {
    from {
      opacity: 0;
      transform: translateY(-2px);
    }
  }
</style>
