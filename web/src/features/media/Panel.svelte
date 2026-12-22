<script lang="ts">
  import { onMount } from 'svelte';
  import { absoluteMediaUrl, acquireBlob } from '../../lib/media/blobs';
  import { config } from '../../app/config';
  import { refreshVideo } from '../../lib/media/transport';
  import type { MediaItem, VideoRecord } from '../../lib/media/types';
  import { setPanelTitle } from '../../app/panel';
  import { href } from '../../app/router.svelte';
  import { formatLongDate } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { lookupMedia } from './registry';
  import { TID } from './testids';

  let { id }: { id: string } = $props();

  let item = $state<MediaItem | null>(null);
  let url = $state<string | null>(null);
  let video = $state<VideoRecord | null>(null);
  let phase = $state<'loading' | 'ready' | 'missing'>('loading');

  onMount(() => {
    let release: (() => void) | null = null;
    let live = true;
    const find = lookupMedia(id) ?? null;
    item = find;

    async function run() {
      let photoPath: string | null = null;
      if (find) {
        if (find.kind === 'video') video = find.video;
        else photoPath = find.photo!.url_full;
      } else {
        try {
          video = await refreshVideo(id);
        } catch {
          photoPath = `${new URL(config.apiUrl, window.location.origin).pathname}/photos/${id}?size=full`;
        }
      }
      if (!live) return;
      const poster = video ? video.url_poster : photoPath;
      if (!poster) return;
      const handle = acquireBlob(poster);
      release = handle.release;
      try {
        const u = await handle.url;
        if (live) {
          url = u;
          phase = 'ready';
        }
      } catch {
        if (live) phase = 'missing';
      }
    }
    void run();
    return () => {
      live = false;
      release?.();
    };
  });

  $effect(() => {
    if (item) setPanelTitle({ kind: 'media', id }, item.parent_label, formatLongDate(item.date));
  });

  const parentHref = $derived(item ? href(item.parent_type === 'observation' ? `/observations?fiche=o:${item.parent_id}` : `/nids/${item.parent_id}`) : null);
  const src = $derived(video?.content_url ? absoluteMediaUrl(video.content_url) : null);
</script>

<div class="media-panel" data-testid={TID.panel}>
  {#if phase === 'loading'}
    <Skeleton variant="block" height="260px" />
  {:else if phase === 'missing'}
    <p class="muted">Ce média n’existe pas ou a été supprimé.</p>
  {:else if video}
    <!-- svelte-ignore a11y_media_has_caption -->
    <video controls playsinline preload="metadata" poster={url ?? undefined} src={src ?? undefined}></video>
  {:else if url}
    <img src={url} alt={item?.parent_label ?? 'Photo'} />
  {/if}
  {#if item}
    <dl>
      <div><dt>Élément</dt><dd><a href={parentHref}>{item.parent_label}</a></dd></div>
      <div><dt>Date</dt><dd>{formatLongDate(item.date)}</dd></div>
      <div><dt>Auteur</dt><dd>{item.author_hidden ? 'Utilisateur masqué' : (item.author_pseudonym ?? 'Compte supprimé')}</dd></div>
    </dl>
  {/if}
</div>

<style>
  .media-panel {
    display: grid;
    gap: var(--space-4);
  }
  img,
  video {
    width: 100%;
    max-height: 60vh;
    object-fit: contain;
    background: var(--surface-muted);
    border-radius: var(--radius-card);
  }
  dl {
    display: grid;
    gap: var(--space-2);
    margin: 0;
  }
  dl div {
    display: grid;
    grid-template-columns: 90px 1fr;
    gap: var(--space-2);
    font: var(--text-md);
  }
  dt {
    color: var(--text-muted);
  }
  dd {
    margin: 0;
  }
</style>
