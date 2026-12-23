<script lang="ts">
  import { untrack } from 'svelte';
  import ChevronLeftIcon from '@lucide/svelte/icons/chevron-left';
  import ChevronRightIcon from '@lucide/svelte/icons/chevron-right';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import EllipsisIcon from '@lucide/svelte/icons/ellipsis';
  import EyeOffIcon from '@lucide/svelte/icons/eye-off';
  import FlagIcon from '@lucide/svelte/icons/flag';
  import MaximizeIcon from '@lucide/svelte/icons/maximize';
  import PlayIcon from '@lucide/svelte/icons/play';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import XIcon from '@lucide/svelte/icons/x';
  import ZoomInIcon from '@lucide/svelte/icons/zoom-in';
  import ZoomOutIcon from '@lucide/svelte/icons/zoom-out';
  import { openReportDialog, toggleBlock } from '../../features/moderation';
  import { downloadBlob } from '../export/download';
  import { session } from '../session/index.svelte';
  import { canEditAnyContent, viewerOf } from '../table/access';
  import IconButton from '../ui/IconButton.svelte';
  import Menu, { type MenuItem } from '../ui/Menu.svelte';
  import { toast } from '../ui/toasts.svelte';
  import { absoluteMediaUrl, acquireBlob, fetchBlob } from './blobs';
  import { clampPan, clampZoom, formatDuration, removeItem, stepIndex, stepZoom } from './lightboxState';
  import { LB } from './lightboxIds';
  import { refreshVideo } from './transport';
  import { trashMedia } from './trash';
  import type { LightboxItem, VideoRecord } from './types';

  let {
    items: initial,
    index: start,
    onclose,
    onchange,
    onremoved,
  }: {
    items: LightboxItem[];
    index: number;
    onclose: () => void;
    onchange?: (item: LightboxItem, index: number) => void;
    onremoved?: (id: string) => void;
  } = $props();

  let items = $state<LightboxItem[]>(untrack(() => initial));
  let index = $state(untrack(() => Math.min(Math.max(0, start), Math.max(0, initial.length - 1))));
  let zoom = $state(1);
  let panX = $state(0);
  let panY = $state(0);
  let dragging = $state(false);
  let fullUrl = $state<string | null>(null);
  let thumbUrl = $state<string | null>(null);
  let posterUrl = $state<string | null>(null);
  let failed = $state(false);
  let videoSrc = $state<string | null>(null);
  let videoError = $state(false);
  let playing = $state(false);
  let root = $state<HTMLElement>();
  let stage = $state<HTMLElement>();
  let video = $state<HTMLVideoElement>();
  let announce = $state('');

  const item = $derived(items[index]);
  const admin = $derived(canEditAnyContent(viewerOf(session.me)));
  const canManage = $derived(!!item && (item.mine || admin));
  const canModerate = $derived(!!item && !item.mine);
  const duration = $derived(item?.kind === 'video' ? formatDuration(item.video?.duration_ms) : null);

  $effect(() => {
    const current = item;
    if (!current) return;
    zoom = 1;
    panX = 0;
    panY = 0;
    failed = false;
    fullUrl = null;
    thumbUrl = null;
    posterUrl = null;
    videoSrc = null;
    videoError = false;
    playing = false;
    let live = true;
    const handles: { release: () => void }[] = [];
    const load = (path: string, set: (u: string) => void, fail?: () => void) => {
      const h = acquireBlob(path);
      handles.push(h);
      h.url.then(
        (u) => live && set(u),
        () => live && fail?.(),
      );
    };
    if (current.kind === 'photo') {
      load(current.thumbUrl, (u) => (thumbUrl = u));
      load(current.fullUrl, (u) => (fullUrl = u), () => (failed = true));
    } else {
      load(current.posterUrl ?? current.fullUrl, (u) => (posterUrl = u), () => (failed = true));
    }
    for (const offset of [-1, 1]) {
      const near = items[index + offset];
      if (near) handles.push(acquireBlob(near.kind === 'photo' ? near.fullUrl : (near.posterUrl ?? near.fullUrl)));
    }
    announce = `${current.title ?? 'Média'}, ${index + 1} sur ${items.length}`;
    onchange?.(current, index);
    return () => {
      live = false;
      handles.forEach((h) => h.release());
    };
  });

  async function resolveVideo(current: LightboxItem): Promise<string | null> {
    let record: VideoRecord | null = current.video ?? null;
    const expires = record?.content_url_expires_at ? Date.parse(record.content_url_expires_at) : 0;
    if (!record?.content_url || expires < Date.now() + 30_000) {
      try {
        record = await refreshVideo(current.id);
        current.video = record;
      } catch {
        return null;
      }
    }
    return record?.content_url ? absoluteMediaUrl(record.content_url) : null;
  }

  async function startVideo() {
    const current = item;
    if (!current || current.kind !== 'video') return;
    if (!videoSrc) {
      const src = await resolveVideo(current);
      if (item !== current) return;
      if (!src) {
        videoError = true;
        return;
      }
      videoSrc = src;
      queueMicrotask(() => void video?.play().catch(() => {}));
      return;
    }
    if (video?.paused) void video.play().catch(() => {});
    else video?.pause();
  }

  function go(direction: 1 | -1) {
    index = stepIndex(index, items.length, direction);
  }

  function setZoom(next: number) {
    zoom = clampZoom(next);
    panX = clampPan(panX, zoom, stage?.clientWidth ?? 0);
    panY = clampPan(panY, zoom, stage?.clientHeight ?? 0);
  }

  function fullscreen() {
    if (document.fullscreenElement) void document.exitFullscreen();
    else void root?.requestFullscreen?.().catch(() => {});
  }

  function typing(target: EventTarget | null): boolean {
    const el = target as HTMLElement | null;
    return !!el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.tagName === 'SELECT' || el.isContentEditable);
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    const target = event.target as HTMLElement | null;
    if (typing(target)) return;
    const inMenu = !!target?.closest('[role="menu"], [aria-haspopup]');
    if (event.key === 'Tab') {
      const focusable = [...(root?.querySelectorAll<HTMLElement>('button:not([disabled]), [href], video[controls], [tabindex="0"]') ?? [])].filter((el) => el.offsetParent !== null);
      if (!focusable.length) return;
      const first = focusable[0]!;
      const last = focusable[focusable.length - 1]!;
      const active = document.activeElement;
      if (!root?.contains(active)) {
        event.preventDefault();
        first.focus();
      } else if (event.shiftKey && active === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && active === last) {
        event.preventDefault();
        first.focus();
      }
      return;
    }
    if (event.key === 'Escape') {
      if (inMenu && target?.closest('[role="menu"]')) return;
      event.preventDefault();
      onclose();
      return;
    }
    if (inMenu) return;
    if (event.key === 'ArrowRight') {
      event.preventDefault();
      if (zoom > 1) panX = clampPan(panX - 60, zoom, stage?.clientWidth ?? 0);
      else go(1);
    } else if (event.key === 'ArrowLeft') {
      event.preventDefault();
      if (zoom > 1) panX = clampPan(panX + 60, zoom, stage?.clientWidth ?? 0);
      else go(-1);
    } else if (event.key === 'ArrowUp' && zoom > 1) {
      event.preventDefault();
      panY = clampPan(panY + 60, zoom, stage?.clientHeight ?? 0);
    } else if (event.key === 'ArrowDown' && zoom > 1) {
      event.preventDefault();
      panY = clampPan(panY - 60, zoom, stage?.clientHeight ?? 0);
    } else if (event.key === ' ') {
      if (target?.tagName === 'BUTTON' || target?.tagName === 'VIDEO') return;
      event.preventDefault();
      void startVideo();
    } else if (event.key === 'f') {
      event.preventDefault();
      fullscreen();
    } else if ((event.key === '+' || event.key === '=') && item?.kind === 'photo') {
      event.preventDefault();
      setZoom(stepZoom(zoom, 1));
    } else if ((event.key === '-' || event.key === '−') && item?.kind === 'photo') {
      event.preventDefault();
      setZoom(stepZoom(zoom, -1));
    } else if (event.key === '0') {
      setZoom(1);
      panX = 0;
      panY = 0;
    }
  }

  $effect(() => {
    queueMicrotask(() => root?.focus());
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => {
      document.body.style.overflow = previous;
    };
  });

  let dragStart: { x: number; y: number; px: number; py: number } | null = null;

  function pointerdown(event: PointerEvent) {
    if (zoom <= 1 || item?.kind !== 'photo') return;
    dragStart = { x: event.clientX, y: event.clientY, px: panX, py: panY };
    dragging = true;
    (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
  }
  function pointermove(event: PointerEvent) {
    if (!dragStart) return;
    panX = clampPan(dragStart.px + event.clientX - dragStart.x, zoom, stage?.clientWidth ?? 0);
    panY = clampPan(dragStart.py + event.clientY - dragStart.y, zoom, stage?.clientHeight ?? 0);
  }
  function pointerup() {
    dragStart = null;
    dragging = false;
  }
  function wheel(event: WheelEvent) {
    if (item?.kind !== 'photo') return;
    event.preventDefault();
    setZoom(stepZoom(zoom, event.deltaY < 0 ? 1 : -1));
  }

  async function download() {
    const current = item;
    if (!current) return;
    try {
      if (current.kind === 'photo') downloadBlob(await fetchBlob(current.fullUrl), `photo-${current.id.slice(0, 8)}.jpg`);
      else {
        const src = await resolveVideo(current);
        if (!src) throw new Error('indisponible');
        const response = await fetch(src);
        downloadBlob(await response.blob(), `video-${current.id.slice(0, 8)}.mp4`);
      }
    } catch {
      toast('Téléchargement impossible.', { tone: 'error' });
    }
  }

  async function trash() {
    const current = item;
    if (!current) return;
    const done = await trashMedia([{ kind: current.kind, id: current.id }]);
    if (!done.length) return;
    const next = removeItem(items, index, current.id);
    onremoved?.(current.id);
    if (!next.items.length) {
      onclose();
      return;
    }
    items = next.items;
    index = next.index;
  }

  const menu = $derived.by<MenuItem[]>(() => {
    const current = item;
    if (!current) return [];
    const list: MenuItem[] = [];
    if (canModerate) {
      list.push({
        id: 'report',
        label: 'Signaler',
        icon: FlagIcon,
        testid: LB.report,
        onselect: () => void openReportDialog({ type: current.kind, id: current.id, authorId: current.authorId, label: current.title }),
      });
      if (current.authorId) list.push({ id: 'block', label: 'Masquer l’auteur', icon: EyeOffIcon, testid: LB.block, onselect: () => void toggleBlock(current.authorId!) });
    }
    if (canManage) {
      list.push({ id: 'download', label: 'Télécharger', icon: DownloadIcon, testid: LB.download, separatorBefore: list.length > 0, onselect: () => void download() });
      list.push({ id: 'trash', label: 'Mettre à la corbeille', icon: Trash2Icon, danger: true, testid: LB.trash, onselect: () => void trash() });
    }
    return list;
  });

</script>

<svelte:window {onkeydown} />

<div
  class="lightbox"
  role="dialog"
  aria-modal="true"
  aria-label="Visionneuse de médias"
  tabindex="-1"
  data-testid={LB.root}
  bind:this={root}
>
  <header>
    <div class="meta">
      <strong>{item?.title ?? ''}</strong>
      <span>{item?.author ? `Par ${item.author}` : item?.subtitle && !item.title ? item.subtitle : ''}</span>
    </div>
    <span class="counter" data-testid={LB.counter}>{index + 1} / {items.length}</span>
    <div class="tools">
      {#if item?.kind === 'photo'}
        <IconButton icon={ZoomOutIcon} label="Réduire" shortcut="−" size="sm" disabled={zoom <= 1} onclick={() => setZoom(stepZoom(zoom, -1))} testid={LB.zoomOut} />
        <IconButton icon={ZoomInIcon} label="Agrandir" shortcut="+" size="sm" onclick={() => setZoom(stepZoom(zoom, 1))} testid={LB.zoomIn} />
      {/if}
      <IconButton icon={MaximizeIcon} label="Plein écran" shortcut="f" size="sm" onclick={fullscreen} testid={LB.fullscreen} />
      {#if menu.length}
        <Menu items={menu} label="Actions sur le média" testid={LB.more}>
          {#snippet trigger({ props })}
            <IconButton icon={EllipsisIcon} label="Plus d’actions" size="sm" {...props} testid={LB.more} />
          {/snippet}
        </Menu>
      {/if}
      <IconButton icon={XIcon} label="Fermer" shortcut="Échap" size="sm" onclick={onclose} testid={LB.close} />
    </div>
  </header>

  <!-- svelte-ignore a11y_no_static_element_interactions -->
  <div
    class={['stage', { grab: zoom > 1, dragging }]}
    bind:this={stage}
    onpointerdown={pointerdown}
    onpointermove={pointermove}
    onpointerup={pointerup}
    onpointercancel={pointerup}
    onwheel={wheel}
  >
    {#if items.length > 1}
      <button class="nav prev" type="button" aria-label="Média précédent" disabled={index === 0} onclick={() => go(-1)} data-testid={LB.prev}>
        <ChevronLeftIcon size={28} />
      </button>
      <button class="nav next" type="button" aria-label="Média suivant" disabled={index === items.length - 1} onclick={() => go(1)} data-testid={LB.next}>
        <ChevronRightIcon size={28} />
      </button>
    {/if}
    {#if item?.kind === 'photo'}
      {#if fullUrl || thumbUrl}
        <img
          src={fullUrl ?? thumbUrl}
          alt={item.title ?? 'Photo'}
          class={{ soft: !fullUrl }}
          style:transform={`translate(${panX}px, ${panY}px) scale(${zoom})`}
          draggable="false"
          data-testid={LB.image}
        />
      {:else if failed}
        <p class="msg">Image indisponible.</p>
      {:else}
        <p class="msg">Chargement…</p>
      {/if}
    {:else if item?.kind === 'video'}
      <div class="player">
        <!-- svelte-ignore a11y_media_has_caption -->
        <video
          bind:this={video}
          src={videoSrc ?? undefined}
          poster={posterUrl ?? undefined}
          controls={!!videoSrc}
          playsinline
          preload="metadata"
          style:aspect-ratio={item.width && item.height ? `${item.width} / ${item.height}` : '16 / 9'}
          onplay={() => (playing = true)}
          onpause={() => (playing = false)}
          onerror={() => videoSrc && (videoError = true)}
          data-testid={LB.video}
        ></video>
        {#if !videoSrc && !failed}
          <button class="play" type="button" aria-label="Lire la vidéo" onclick={startVideo}>
            <PlayIcon size={30} fill="currentColor" />
            {#if duration}<span>{duration}</span>{/if}
          </button>
        {/if}
        {#if videoError}<p class="msg err">Lecture impossible : la vidéo n’est pas disponible.</p>{/if}
      </div>
    {/if}
  </div>
  <p class="sr" aria-live="polite">{announce}</p>
</div>

<style>
  .lightbox {
    position: fixed;
    inset: 0;
    z-index: 900;
    display: grid;
    grid-template-rows: auto 1fr;
    background: #0b1318;
    color: #f3eedc;
    outline: none;
  }
  header {
    display: flex;
    align-items: center;
    gap: var(--space-4);
    padding: var(--space-2) var(--space-4);
    background: rgb(11 19 24 / 0.92);
    border-bottom: 1px solid rgb(255 255 255 / 0.1);
    min-height: 48px;
  }
  .meta {
    display: grid;
    min-width: 0;
    flex: 1;
  }
  .meta strong {
    font: var(--title-sm);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .meta span {
    font: var(--text-sm);
    color: #a9bac4;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .counter {
    font: var(--text-md);
    font-variant-numeric: tabular-nums;
    color: #d7dee3;
  }
  .tools {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    --text: #f3eedc;
    --hover: rgb(255 255 255 / 0.12);
    --pressed: rgb(255 255 255 / 0.2);
    --focus: #7fb2ff;
  }
  .stage {
    position: relative;
    display: grid;
    place-items: center;
    overflow: hidden;
    min-height: 0;
    touch-action: none;
  }
  .stage.grab {
    cursor: grab;
  }
  .stage.dragging {
    cursor: grabbing;
  }
  img {
    max-width: 100%;
    max-height: 100%;
    object-fit: contain;
    user-select: none;
    transition: transform 60ms linear;
  }
  img.soft {
    filter: blur(2px);
  }
  .stage.dragging img {
    transition: none;
  }
  .nav {
    position: absolute;
    top: 50%;
    z-index: 2;
    display: grid;
    place-items: center;
    width: 44px;
    height: 64px;
    margin-top: -32px;
    border: 0;
    border-radius: var(--radius-control);
    background: rgb(11 19 24 / 0.55);
    color: #f3eedc;
    cursor: pointer;
  }
  .nav:hover:not(:disabled) {
    background: rgb(255 255 255 / 0.18);
  }
  .nav:focus-visible {
    outline: 2px solid #7fb2ff;
    outline-offset: 2px;
  }
  .nav:disabled {
    opacity: 0.25;
    cursor: default;
  }
  .prev {
    inset-inline-start: var(--space-4);
  }
  .next {
    inset-inline-end: var(--space-4);
  }
  .player {
    position: relative;
    display: grid;
    place-items: center;
    width: 100%;
    height: 100%;
    padding: var(--space-4);
    box-sizing: border-box;
  }
  video {
    width: min(100%, 1100px);
    max-height: 100%;
    object-fit: contain;
    background: #000;
  }
  .play {
    position: absolute;
    inset: 0;
    margin: auto;
    width: 80px;
    height: 80px;
    display: grid;
    place-items: center;
    align-content: center;
    gap: 2px;
    border: 2px solid rgb(255 255 255 / 0.85);
    border-radius: 50%;
    background: rgb(11 19 24 / 0.6);
    color: #fff;
    cursor: pointer;
    font: var(--text-xs);
    font-variant-numeric: tabular-nums;
  }
  .play:hover {
    background: rgb(11 19 24 / 0.8);
  }
  .play:focus-visible {
    outline: 2px solid #7fb2ff;
    outline-offset: 3px;
  }
  .msg {
    margin: 0;
    font: var(--text-md);
    color: #a9bac4;
  }
  .msg.err {
    position: absolute;
    inset-block-end: var(--space-6);
    padding: var(--space-2) var(--space-3);
    background: rgb(11 19 24 / 0.85);
    border-radius: var(--radius-control);
    color: #f6b3ac;
  }
  .sr {
    position: absolute;
    width: 1px;
    height: 1px;
    overflow: hidden;
    clip-path: inset(50%);
  }
</style>
