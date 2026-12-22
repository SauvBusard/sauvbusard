<script lang="ts">
  import { untrack, type Snippet } from 'svelte';
  import MinusIcon from '@lucide/svelte/icons/minus';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import RotateCwIcon from '@lucide/svelte/icons/rotate-cw';
  import ScanIcon from '@lucide/svelte/icons/scan';
  import XIcon from '@lucide/svelte/icons/x';
  import { prefs } from '../../app/prefs.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { CardImage } from './cardImage.svelte';
  import { apply, clampPan, FIT, viewerKey, zoomLabel, type ViewerAction, type ViewerState } from './viewerState';

  let {
    open = $bindable(false),
    title,
    subtitle,
    alt,
    path,
    prefix,
    dialogTestid,
    errorTestid,
    errorText,
    suspended = false,
    onclose,
    actions,
  }: {
    open?: boolean;
    title: string;
    subtitle?: string;
    alt: string;
    path: string;
    prefix: string;
    dialogTestid: string;
    errorTestid: string;
    errorText: (error: unknown) => string;
    suspended?: boolean;
    onclose?: () => void;
    actions?: Snippet;
  } = $props();

  const image = new CardImage();
  let view = $state<ViewerState>({ ...FIT });
  let stageW = $state(0);
  let stageH = $state(0);
  let announce = $state('');
  let drag: { x: number; y: number; panX: number; panY: number } | null = null;

  $effect(() => {
    if (!open) return;
    view = { ...FIT };
    announce = '';
    const source = path;
    untrack(() => void image.load(source));
    return () => untrack(() => image.release());
  });

  const odd = $derived(view.turns % 2 === 1);
  const maxW = $derived(Math.max(0, odd ? stageH : stageW));
  const maxH = $derived(Math.max(0, odd ? stageW : stageH));

  function run(action: ViewerAction) {
    view = apply(view, action);
    announce = action === 'rotate' ? `Pivoté de ${view.turns * 90} degrés` : action === 'fit' ? 'Image ajustée' : zoomLabel(view.zoom);
  }

  function close() {
    open = false;
  }

  function onkeydown(event: KeyboardEvent) {
    if (!open || suspended) return;
    if (event.key === 'Escape') {
      event.preventDefault();
      close();
      return;
    }
    const target = event.target as HTMLElement | null;
    if (target?.closest('input, textarea, select')) return;
    const action = prefs.shortcuts ? viewerKey(event) : null;
    if (!action) return;
    event.preventDefault();
    run(action);
  }

  function onwheel(event: WheelEvent) {
    if (!event.ctrlKey) return;
    event.preventDefault();
    run(event.deltaY < 0 ? 'zoom_in' : 'zoom_out');
  }

  function down(event: PointerEvent) {
    if (view.zoom <= 1) return;
    drag = { x: event.clientX, y: event.clientY, panX: view.panX, panY: view.panY };
    (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
  }

  function move(event: PointerEvent) {
    if (!drag) return;
    view = {
      ...view,
      panX: clampPan(drag.panX + event.clientX - drag.x, view.zoom, stageW),
      panY: clampPan(drag.panY + event.clientY - drag.y, view.zoom, stageH),
    };
  }

  function up() {
    drag = null;
  }

  function pan(event: KeyboardEvent) {
    if (view.zoom <= 1) return;
    const step = 40;
    const delta: Record<string, [number, number]> = { ArrowLeft: [step, 0], ArrowRight: [-step, 0], ArrowUp: [0, step], ArrowDown: [0, -step] };
    const d = delta[event.key];
    if (!d) return;
    event.preventDefault();
    view = { ...view, panX: clampPan(view.panX + d[0], view.zoom, stageW), panY: clampPan(view.panY + d[1], view.zoom, stageH) };
  }
</script>

<svelte:window {onkeydown} />

<Dialog bind:open {title} description={subtitle} width={1080} closable={false} testid={dialogTestid} {onclose}>
  {#snippet header()}
    <IconButton icon={XIcon} label="Fermer" shortcut="Échap" size="sm" onclick={close} testid="{prefix}.close" tooltip="left" />
  {/snippet}

  <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
  <div
    class={['stage', { zoomed: view.zoom > 1 }]}
    bind:clientWidth={stageW}
    bind:clientHeight={stageH}
    role="group"
    aria-label="Image de la carte"
    tabindex="0"
    onkeydown={pan}
    onwheel={onwheel}
    onpointerdown={down}
    onpointermove={move}
    onpointerup={up}
    onpointercancel={up}
  >
    {#if image.url}
      <img
        src={image.url}
        {alt}
        draggable="false"
        data-testid="{prefix}.image"
        data-zoom={view.zoom}
        data-turns={view.turns}
        style:max-width="{maxW}px"
        style:max-height="{maxH}px"
        style:transform="translate({view.panX}px, {view.panY}px) rotate({view.turns * 90}deg) scale({view.zoom})"
      />
    {:else if image.error}
      <p class="error" role="alert" data-testid={errorTestid}>{errorText(image.error)}</p>
    {:else}
      <div class="loading"><Skeleton variant="block" height="60%" width="70%" label="Chargement de la carte" /></div>
    {/if}
  </div>
  <p class="sr-only" aria-live="polite" data-testid="{prefix}.announce">{announce}</p>

  {#snippet footer()}
    <div class="bar">
      <div class="tools" role="group" aria-label="Commandes de l’image">
        <Button size="sm" icon={MinusIcon} onclick={() => run('zoom_out')} disabled={!image.url} testid="{prefix}.zoom_out" aria-keyshortcuts="-">Zoom arrière</Button>
        <Button size="sm" icon={PlusIcon} onclick={() => run('zoom_in')} disabled={!image.url} testid="{prefix}.zoom_in" aria-keyshortcuts="+">Zoom avant</Button>
        <Button size="sm" icon={ScanIcon} onclick={() => run('fit')} disabled={!image.url} testid="{prefix}.fit" aria-keyshortcuts="0">Ajuster</Button>
        <Button size="sm" icon={RotateCwIcon} onclick={() => run('rotate')} disabled={!image.url} testid="{prefix}.rotate" aria-keyshortcuts="t">Pivoter</Button>
        <span class="zoom tnum" aria-hidden="true">{Math.round(view.zoom * 100)} %</span>
      </div>
      {#if actions}<div class="actions">{@render actions()}</div>{/if}
    </div>
  {/snippet}
</Dialog>

<style>
  .stage {
    position: relative;
    display: grid;
    place-items: center;
    height: min(64vh, 640px);
    overflow: hidden;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: #1b1f22;
    touch-action: none;
  }
  .stage.zoomed {
    cursor: grab;
  }
  .stage:focus-visible {
    outline: 2px solid var(--focus, var(--primary));
    outline-offset: 2px;
  }
  img {
    display: block;
    object-fit: contain;
    user-select: none;
    transition: transform var(--dur-fast) var(--ease);
  }
  @media (prefers-reduced-motion: reduce) {
    img {
      transition: none;
    }
  }
  .loading {
    display: grid;
    width: 100%;
    height: 100%;
    place-items: center;
  }
  .error {
    margin: 0;
    padding: var(--space-3);
    color: #f3eedc;
    text-align: center;
  }
  .bar {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2) var(--space-4);
    width: 100%;
  }
  .tools,
  .actions {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
  }
  .zoom {
    min-width: 3.5ch;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  :global(dialog.dialog[data-testid='admin.card_viewer.dialog']),
  :global(dialog.dialog[data-testid='account.card.viewer']) {
    max-height: calc(100vh - 32px);
  }
  @media (max-width: 720px) {
    :global(dialog.dialog[data-testid='admin.card_viewer.dialog']),
    :global(dialog.dialog[data-testid='account.card.viewer']) {
      width: 100vw;
      max-width: 100vw;
      height: 100vh;
      max-height: 100vh;
      border-radius: 0;
    }
    .stage {
      height: 50vh;
    }
  }
</style>
