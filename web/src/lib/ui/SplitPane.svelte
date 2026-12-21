<script lang="ts">
  import type { Snippet } from 'svelte';

  let {
    ratio = $bindable(0.5),
    orientation = 'horizontal',
    min = 0.2,
    max = 0.8,
    label = 'Redimensionner',
    onchange,
    first,
    second,
    testid,
  }: {
    ratio?: number;
    orientation?: 'horizontal' | 'vertical';
    min?: number;
    max?: number;
    label?: string;
    onchange?: (ratio: number, final: boolean) => void;
    first: Snippet;
    second: Snippet;
    testid?: string;
  } = $props();

  let root = $state<HTMLElement>();
  let dragging = $state(false);
  const clamp = (v: number) => Math.min(max, Math.max(min, v));

  function set(value: number, final: boolean) {
    ratio = Math.round(clamp(value) * 100) / 100;
    onchange?.(ratio, final);
  }

  function onpointerdown(e: PointerEvent) {
    if (e.button !== 0 || !root) return;
    dragging = true;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
  }
  function onpointermove(e: PointerEvent) {
    if (!dragging || !root) return;
    const box = root.getBoundingClientRect();
    set(orientation === 'horizontal' ? (e.clientX - box.left) / box.width : (e.clientY - box.top) / box.height, false);
  }
  function onpointerup() {
    if (!dragging) return;
    dragging = false;
    onchange?.(ratio, true);
  }
  function onkeydown(e: KeyboardEvent) {
    const step = e.shiftKey ? 0.1 : 0.02;
    const back = orientation === 'horizontal' ? 'ArrowLeft' : 'ArrowUp';
    const fwd = orientation === 'horizontal' ? 'ArrowRight' : 'ArrowDown';
    if (e.key === back) set(ratio - step, true);
    else if (e.key === fwd) set(ratio + step, true);
    else if (e.key === 'Home') set(min, true);
    else if (e.key === 'End') set(max, true);
    else if (e.key === 'Enter') set(0.5, true);
    else return;
    e.preventDefault();
  }
</script>

<div class={['split', orientation, { dragging }]} bind:this={root} style:--ratio={ratio} data-testid={testid}>
  <div class="pane">{@render first()}</div>
  <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
  <div
    class="sep"
    role="separator"
    tabindex="0"
    aria-label={label}
    aria-orientation={orientation === 'horizontal' ? 'vertical' : 'horizontal'}
    aria-valuenow={Math.round(ratio * 100)}
    aria-valuemin={Math.round(min * 100)}
    aria-valuemax={Math.round(max * 100)}
    {onpointerdown}
    {onpointermove}
    {onpointerup}
    onpointercancel={onpointerup}
    ondblclick={() => set(0.5, true)}
    {onkeydown}
  ></div>
  <div class="pane">{@render second()}</div>
</div>

<style>
  .split {
    display: grid;
    width: 100%;
    height: 100%;
    min-height: 0;
  }
  .horizontal {
    grid-template-columns: calc(var(--ratio) * 100%) 1px 1fr;
  }
  .vertical {
    grid-template-rows: calc(var(--ratio) * 100%) 1px 1fr;
  }
  .pane {
    min-width: 0;
    min-height: 0;
    overflow: hidden;
  }
  .sep {
    position: relative;
    background: var(--border);
    touch-action: none;
    z-index: 2;
  }
  .sep::before {
    content: '';
    position: absolute;
    inset: 0 -4px;
  }
  .vertical .sep::before {
    inset: -4px 0;
  }
  .horizontal .sep {
    cursor: col-resize;
  }
  .vertical .sep {
    cursor: row-resize;
  }
  .sep:hover,
  .dragging .sep {
    background: var(--primary);
  }
  .sep:focus-visible {
    outline: none;
    background: var(--focus);
    box-shadow: 0 0 0 1px var(--focus);
  }
  .dragging {
    user-select: none;
  }
</style>
