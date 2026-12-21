<script lang="ts">
  import CircleAlertIcon from '@lucide/svelte/icons/circle-alert';
  import CircleCheckIcon from '@lucide/svelte/icons/circle-check';
  import PlayIcon from '@lucide/svelte/icons/play';
  import SlidersHorizontalIcon from '@lucide/svelte/icons/sliders-horizontal';
  import TriangleAlertIcon from '@lucide/svelte/icons/triangle-alert';
  import Button from '../ui/Button.svelte';
  import IconButton from '../ui/IconButton.svelte';
  import ProgressBar from '../ui/ProgressBar.svelte';
  import XIcon from '@lucide/svelte/icons/x';
  import { formatBytes } from '../ui/format';
  import { UP } from './ids';
  import type { QueueItem } from './queue.svelte';
  import VideoTrim from './VideoTrim.svelte';
  import { formatClock } from './videoPlan';

  let {
    item,
    index,
    file,
    maxSeconds = 30,
    onretouch,
    onremove,
    onstart,
    ontranscode,
    onretrim,
  }: {
    item: QueueItem;
    index: number;
    file: File | undefined;
    maxSeconds?: number;
    onretouch: () => void;
    onremove: () => void;
    onstart: (start: number) => void;
    ontranscode: () => void;
    onretrim: () => void;
  } = $props();

  const working = $derived(item.status === 'preparing' || item.status === 'transcoding' || item.status === 'uploading');
  const wide = $derived(item.kind === 'video' && (item.status === 'trim' || item.status === 'transcoding'));
  const label = $derived(
    {
      preparing: 'Encodage',
      ready: 'Prêt',
      trim: 'Choisir la séquence',
      transcoding: 'Transcodage',
      uploading: 'Envoi',
      done: 'Envoyé',
      error: 'Refusé',
    }[item.status],
  );
</script>

<li class={['card', item.status, { wide }]} data-testid={UP.item(index)} data-status={item.status} data-kind={item.kind}>
  <div class="head">
    <div class="pic">
      {#if item.previewUrl}
        <img src={item.previewUrl} alt="" />
        {#if item.kind === 'video'}
          <span class="dur" data-testid={UP.duration(index)}><PlayIcon size={10} fill="currentColor" aria-hidden="true" />{formatClock(item.duration)}</span>
        {/if}
      {:else if item.kind === 'video'}
        <span class="ph"><PlayIcon size={18} aria-hidden="true" /></span>
      {:else}
        <span class="ph"></span>
      {/if}
    </div>
    <div class="info">
      <span class="name" title={item.name}>{item.name}</span>
      <span class="state" data-testid={UP.status(index)}>
        {#if item.status === 'ready' || item.status === 'done'}
          <CircleCheckIcon size={14} aria-hidden="true" />
          <span class="tnum">{formatBytes(item.bytes)}</span>
          <span class="sr">{label}</span>
        {:else if item.status === 'error'}
          <CircleAlertIcon size={14} aria-hidden="true" />{label}
        {:else}
          {label}{#if working && item.progress > 0}<span class="tnum">{Math.round(item.progress * 100)} %</span>{/if}
        {/if}
      </span>
    </div>
    <IconButton icon={XIcon} label="Retirer {item.name}" size="sm" onclick={onremove} testid={UP.remove(index)} tooltip="top" disabled={item.status === 'uploading'} />
  </div>

  {#if item.status === 'error' && item.error}
    <p class="err" role="alert" data-testid={UP.error(index)}>{item.error}</p>
  {/if}
  {#if item.blurry && item.kind === 'photo' && item.status !== 'error'}
    <p class="warn" data-testid={UP.blur(index)}><TriangleAlertIcon size={14} aria-hidden="true" />Photo floue ?</p>
  {/if}
  {#if item.note}<p class="note">{item.note}</p>{/if}
  {#if working}
    <ProgressBar label="{label} de {item.name}" value={Math.round(item.progress * 100)} testid={UP.progress(index)} />
  {/if}

  {#if item.kind === 'video' && (item.status === 'trim' || item.status === 'transcoding') && file && item.window}
    <VideoTrim {file} duration={item.duration} start={item.window.start} max={maxSeconds} {index} {onstart} />
    {#if item.status === 'trim'}
      {#if item.error}<p class="err" role="alert" data-testid={UP.error(index)}>{item.error}</p>{/if}
      <div class="actions"><Button size="sm" variant="primary" onclick={ontranscode} testid={UP.video.transcode}>Transcoder</Button></div>
    {/if}
  {/if}

  {#if item.status === 'ready' && item.kind === 'photo'}
    <div class="actions"><Button size="sm" icon={SlidersHorizontalIcon} onclick={onretouch} testid={UP.retouch(index)}>Retoucher</Button></div>
  {:else if item.status === 'ready' && item.kind === 'video'}
    <div class="actions"><Button size="sm" variant="quiet" onclick={onretrim}>Changer la séquence</Button></div>
  {/if}
</li>

<style>
  .card {
    display: grid;
    align-content: start;
    gap: var(--space-2);
    padding: var(--space-2);
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    min-width: 0;
  }
  .card.error {
    border-color: var(--danger);
  }
  .card.wide {
    grid-column: 1 / -1;
  }
  .head {
    display: grid;
    grid-template-columns: 56px minmax(0, 1fr) auto;
    gap: var(--space-2);
    align-items: center;
  }
  .pic {
    position: relative;
    width: 56px;
    height: 56px;
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    overflow: hidden;
  }
  img {
    width: 100%;
    height: 100%;
    object-fit: cover;
    display: block;
  }
  .ph {
    display: grid;
    place-items: center;
    height: 100%;
    color: var(--text-muted);
  }
  .dur {
    position: absolute;
    inset-inline-end: 2px;
    inset-block-end: 2px;
    display: inline-flex;
    align-items: center;
    gap: 2px;
    padding: 0 4px;
    border-radius: var(--radius-control);
    background: rgb(0 0 0 / 0.72);
    color: #fff;
    font-size: 10px;
    font-variant-numeric: tabular-nums;
  }
  .info {
    display: grid;
    gap: 2px;
    min-width: 0;
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font: var(--text-sm);
    color: var(--text);
  }
  .state {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .card.ready .state,
  .card.done .state {
    color: var(--primary);
  }
  .card.error .state {
    color: var(--danger);
  }
  .err,
  .warn,
  .note {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    margin: 0;
    font: var(--text-xs);
  }
  .err {
    color: var(--danger);
  }
  .warn {
    color: var(--warning-text);
  }
  .note {
    color: var(--text-muted);
  }
  .actions {
    display: flex;
    gap: var(--space-2);
  }
  .sr {
    position: absolute;
    width: 1px;
    height: 1px;
    overflow: hidden;
    clip-path: inset(50%);
  }
</style>
