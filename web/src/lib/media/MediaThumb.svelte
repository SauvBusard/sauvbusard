<script lang="ts">
  import ImageOffIcon from '@lucide/svelte/icons/image-off';
  import PlayIcon from '@lucide/svelte/icons/play';
  import { acquireBlob } from './blobs';

  let {
    src,
    alt,
    width,
    height,
    duration,
    testid,
    fit = 'cover',
  }: {
    src: string;
    alt: string;
    width?: number | null;
    height?: number | null;
    duration?: string | null;
    testid?: string;
    fit?: 'cover' | 'contain';
  } = $props();

  let host = $state<HTMLElement>();
  let visible = $state(false);
  let url = $state<string | null>(null);
  let failed = $state(false);

  $effect(() => {
    if (!host) return;
    const observer = new IntersectionObserver(([entry]) => (visible = !!entry?.isIntersecting), { rootMargin: '240px' });
    observer.observe(host);
    return () => observer.disconnect();
  });

  $effect(() => {
    if (!visible) return;
    const path = src;
    const handle = acquireBlob(path);
    failed = false;
    let live = true;
    handle.url.then(
      (u) => {
        if (live) url = u;
      },
      () => {
        if (live) failed = true;
      },
    );
    return () => {
      live = false;
      url = null;
      handle.release();
    };
  });
</script>

<span class="thumb" bind:this={host} data-testid={testid} style:aspect-ratio={width && height ? `${width} / ${height}` : undefined}>
  {#if url}
    <img src={url} {alt} loading="lazy" decoding="async" style:object-fit={fit} />
  {:else if failed}
    <span class="ph" role="img" aria-label="Image indisponible"><ImageOffIcon size={20} /></span>
  {:else}
    <span class="ph" aria-hidden="true"></span>
  {/if}
  {#if duration}
    <span class="dur"><PlayIcon size={10} aria-hidden="true" fill="currentColor" />{duration}</span>
  {/if}
</span>

<style>
  .thumb {
    position: relative;
    display: block;
    width: 100%;
    background: var(--surface-muted);
    overflow: hidden;
  }
  img {
    display: block;
    width: 100%;
    height: 100%;
  }
  .ph {
    display: grid;
    place-items: center;
    width: 100%;
    height: 100%;
    min-height: 60px;
    color: var(--text-muted);
  }
  .dur {
    position: absolute;
    inset-inline-end: var(--space-1);
    inset-block-end: var(--space-1);
    display: inline-flex;
    align-items: center;
    gap: 3px;
    padding: 1px 5px;
    border-radius: var(--radius-control);
    background: rgb(0 0 0 / 0.72);
    color: #fff;
    font-size: 11px;
    font-variant-numeric: tabular-nums;
  }
</style>
