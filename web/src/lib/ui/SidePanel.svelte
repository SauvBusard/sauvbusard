<script lang="ts">
  import type { Snippet } from 'svelte';
  import XIcon from '@lucide/svelte/icons/x';
  import IconButton from './IconButton.svelte';

  let {
    title,
    subtitle,
    width = $bindable(480),
    min = 400,
    max = 640,
    modal = false,
    testid,
    onclose,
    actions,
    footer,
    children,
    onresize,
  }: {
    title: string;
    subtitle?: string;
    width?: number;
    min?: number;
    max?: number;
    modal?: boolean;
    testid?: string;
    onclose: () => void;
    actions?: Snippet;
    footer?: Snippet;
    children: Snippet;
    onresize?: (width: number) => void;
  } = $props();

  const id = $props.id();
  let heading = $state<HTMLElement>();
  let dragging = $state(false);
  let startX = 0;
  let startW = 0;

  $effect(() => {
    void title;
    heading?.focus();
  });

  const clamp = (v: number) => Math.round(Math.min(max, Math.max(min, v)));
  function down(e: PointerEvent) {
    dragging = true;
    startX = e.clientX;
    startW = width;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
  }
  function move(e: PointerEvent) {
    if (dragging) width = clamp(startW + (startX - e.clientX));
  }
  function up() {
    if (!dragging) return;
    dragging = false;
    onresize?.(width);
  }
  function key(e: KeyboardEvent) {
    const step = e.shiftKey ? 40 : 16;
    if (e.key === 'ArrowLeft') width = clamp(width + step);
    else if (e.key === 'ArrowRight') width = clamp(width - step);
    else return;
    e.preventDefault();
    onresize?.(width);
  }
</script>

{#if modal}<div class="scrim" role="presentation" onclick={onclose}></div>{/if}
<aside
  class={['panel', { modal, dragging }]}
  style:--w="{width}px"
  aria-labelledby="{id}-title"
  data-testid={testid}>
  {#if !modal}
    <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
    <div
      class="grip"
      role="separator"
      tabindex="0"
      aria-label="Largeur du panneau"
      aria-orientation="vertical"
      aria-valuenow={width}
      aria-valuemin={min}
      aria-valuemax={max}
      data-testid="panel.resize"
      onpointerdown={down}
      onpointermove={move}
      onpointerup={up}
      onpointercancel={up}
      ondblclick={() => {
        width = 480;
        onresize?.(width);
      }}
      onkeydown={key}
    ></div>
  {/if}
  <header>
    <div class="titles">
      <h2 id="{id}-title" tabindex="-1" bind:this={heading}>{title}</h2>
      {#if subtitle}<p class="sub">{subtitle}</p>{/if}
    </div>
    {@render actions?.()}
    <IconButton icon={XIcon} label="Fermer le panneau" shortcut="Escape" onclick={onclose} testid="panel.close" tooltip="left" />
  </header>
  <div class="body">{@render children()}</div>
  {#if footer}<footer>{@render footer()}</footer>{/if}
</aside>

<style>
  .panel {
    position: relative;
    display: flex;
    flex-direction: column;
    width: var(--w);
    height: 100%;
    min-height: 0;
    border-left: 1px solid var(--border);
    background: var(--surface);
    animation: slide var(--dur-panel) var(--ease);
  }
  .modal {
    position: fixed;
    top: var(--topbar-height);
    right: 0;
    bottom: 0;
    z-index: 40;
    width: min(400px, 100vw);
    box-shadow: var(--shadow-3);
  }
  .scrim {
    position: fixed;
    inset: var(--topbar-height) 0 0 0;
    z-index: 39;
    background: var(--scrim);
  }
  .grip {
    position: absolute;
    left: -4px;
    top: 0;
    bottom: 0;
    width: 8px;
    cursor: col-resize;
    z-index: 3;
    touch-action: none;
  }
  .grip:hover::after,
  .dragging .grip::after,
  .grip:focus-visible::after {
    content: '';
    position: absolute;
    left: 3px;
    top: 0;
    bottom: 0;
    width: 2px;
    background: var(--primary);
  }
  .grip:focus-visible {
    outline: none;
  }
  .grip:focus-visible::after {
    background: var(--focus);
  }
  header {
    position: sticky;
    top: 0;
    display: flex;
    align-items: flex-start;
    gap: var(--space-2);
    padding: var(--space-3) var(--space-3) var(--space-3) var(--space-4);
    border-bottom: 1px solid var(--border);
    background: var(--surface);
  }
  .titles {
    flex: 1;
    min-width: 0;
    padding-top: var(--space-1);
  }
  h2 {
    font: var(--title-sm);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .sub {
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .body {
    flex: 1;
    min-height: 0;
    overflow: auto;
  }
  footer {
    display: flex;
    gap: var(--space-2);
    justify-content: flex-end;
    padding: var(--space-3) var(--space-4);
    border-top: 1px solid var(--border);
    background: var(--surface-muted);
  }
  .dragging {
    user-select: none;
  }
  @keyframes slide {
    from {
      transform: translateX(16px);
      opacity: 0;
    }
  }
</style>
