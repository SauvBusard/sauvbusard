<script lang="ts">
  import { onMount } from 'svelte';
  import FileDrop from '../ui/FileDrop.svelte';
  import { DEFAULT_LIMITS, type MediaLimits, type Remaining } from './limits';
  import { UP } from './ids';
  import { installLeaveGuard } from './leaveGuard';
  import { trackUnsaved } from '../session/useUnsaved.svelte';
  import PhotoEditor from './PhotoEditor.svelte';
  import type { MediaQueue } from './queue.svelte';
  import UploadItem from './UploadItem.svelte';
  import { VIDEO_UNSUPPORTED_MESSAGE } from './errors';
  import { NO_EDIT, type PhotoEdit } from './imageEdit';
  import { href } from '../../app/router.svelte';

  let {
    queue,
    remaining,
    limits = DEFAULT_LIMITS,
    label = 'Médias',
    scope,
    disabled = false,
  }: {
    queue: MediaQueue;
    remaining: Remaining;
    limits?: MediaLimits;
    label?: string;
    scope?: HTMLElement | null;
    disabled?: boolean;
  } = $props();

  let editing = $state<string | null>(null);
  let editOpen = $state(false);
  let editBitmap = $state<ImageBitmap | null>(null);
  let editInitial = $state<PhotoEdit>({ ...NO_EDIT });

  const photosLeft = $derived(Math.max(0, remaining.photos - queue.counts.photos));
  const videosLeft = $derived(Math.max(0, remaining.videos - queue.counts.videos));
  const done = $derived(queue.items.filter((i) => i.status === 'done').length);
  const photoTotal = $derived(queue.items.filter((i) => i.kind === 'photo' && i.status !== 'error').length);
  const videoTotal = $derived(queue.items.filter((i) => i.kind === 'video' && i.status !== 'error').length);

  trackUnsaved(() => false, () => queue.uploading);

  onMount(() => {
    const stopGuard = installLeaveGuard(() => queue.uploading);
    const target = scope ?? document.body;
    const over = (e: DragEvent) => {
      if (e.dataTransfer?.types.includes('Files')) e.preventDefault();
    };
    const drop = (e: DragEvent) => {
      if (!e.dataTransfer?.files.length || disabled) return;
      e.preventDefault();
      queue.add(Array.from(e.dataTransfer.files));
    };
    const paste = (e: ClipboardEvent) => {
      const inField = (e.target as HTMLElement | null)?.closest('input, textarea, [contenteditable]');
      const files = Array.from(e.clipboardData?.files ?? []).filter((f) => f.type.startsWith('image/'));
      if (inField && !files.length) return;
      if (!files.length || disabled) return;
      e.preventDefault();
      queue.add(files);
    };
    target.addEventListener('dragover', over);
    target.addEventListener('drop', drop);
    document.addEventListener('paste', paste);
    return () => {
      stopGuard();
      target.removeEventListener('dragover', over);
      target.removeEventListener('drop', drop);
      document.removeEventListener('paste', paste);
    };
  });

  async function retouch(key: string) {
    const bitmap = await queue.loadBitmap(key);
    if (!bitmap) return;
    editing = key;
    editBitmap = bitmap;
    editInitial = queue.items.find((i) => i.key === key)?.edit ?? { ...NO_EDIT };
    editOpen = true;
  }

  function applyEdit(edit: PhotoEdit) {
    if (editing) void queue.retouch(editing, edit);
    editing = null;
  }
</script>

<div class="dz" data-testid="upload.zone">
  <FileDrop
    {label}
    accept="image/*,video/*,.heic,.heif"
    multiple
    disabled={disabled || (photosLeft === 0 && videosLeft === 0)}
    prompt={`Déposez photos (${photosLeft}) et vidéo (${videosLeft}) ou`}
    onfiles={(files) => queue.add(files)}
    testid={UP.dropzone}
  />
  {#if queue.notice}
    <p class="limit" role="status" data-testid={UP.limit}>{queue.notice}</p>
  {/if}
  {#if queue.videoOk === false}
    <p class="soft" data-testid={UP.videoUnsupported}>
      {VIDEO_UNSUPPORTED_MESSAGE} <a href={href('/a-propos')}>L’app mobile</a>
    </p>
  {/if}
  {#if queue.items.length}
    <ul class="grid">
      {#each queue.items as item, i (item.key)}
        <UploadItem
          {item}
          index={i}
          file={queue.fileOf(item.key)}
          maxSeconds={limits.video_max_duration_ms / 1000}
          onretouch={() => retouch(item.key)}
          onremove={() => queue.remove(item.key)}
          onstart={(s) => queue.setStart(item.key, s)}
          ontranscode={() => queue.transcode(item.key)}
          onretrim={() => queue.retrim(item.key)}
        />
      {/each}
    </ul>
  {/if}
  <p class="legal">
    Évitez de photographier ou filmer des personnes ou des plaques ; le son n’est pas conservé.
    <span class="count tnum">{photoTotal}/{remaining.photos} photos · {videoTotal}/{remaining.videos} vidéo{remaining.videos > 1 ? 's' : ''}{done ? ` · ${done} envoyé${done > 1 ? 's' : ''}` : ''}</span>
  </p>
</div>

<PhotoEditor bind:open={editOpen} bitmap={editBitmap} initial={editInitial} ondone={applyEdit} />

<style>
  .dz {
    display: grid;
    gap: var(--space-2);
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
    gap: var(--space-2);
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .limit {
    margin: 0;
    padding: var(--space-2) var(--space-3);
    background: var(--warning-surface);
    color: var(--warning-text);
    border-radius: var(--radius-control);
    font: var(--text-sm);
  }
  .soft,
  .legal {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .legal {
    display: flex;
    flex-wrap: wrap;
    justify-content: space-between;
    gap: var(--space-2);
  }
</style>
