<script lang="ts">
  import PlayIcon from '@lucide/svelte/icons/play';
  import { loadBlobUrl } from './thumbs';

  let {
    src,
    label,
    video = false,
    duration,
    testid,
    onopen,
  }: { src: string; label: string; video?: boolean; duration?: string; testid?: string; onopen?: (event: MouseEvent) => void } = $props();

  let url = $state<string | null>(null);
  let failed = $state(false);

  $effect(() => {
    const controller = new AbortController();
    let created: string | null = null;
    url = null;
    failed = false;
    loadBlobUrl(src, controller.signal)
      .then((u) => {
        created = u;
        if (controller.signal.aborted) URL.revokeObjectURL(u);
        else url = u;
      })
      .catch((e) => {
        if (!(e instanceof DOMException && e.name === 'AbortError')) failed = true;
      });
    return () => {
      controller.abort();
      if (created) URL.revokeObjectURL(created);
    };
  });
</script>

{#snippet face()}
  {#if url}
    <img src={url} alt="" loading="lazy" decoding="async" />
  {:else if failed}
    <span class="fail">Indisponible</span>
  {/if}
  {#if video}
    <span class="play"><PlayIcon size={14} strokeWidth={2} aria-hidden="true" />{#if duration}<span class="tnum">{duration}</span>{/if}</span>
  {/if}
{/snippet}

{#if onopen}
  <button type="button" class="thumb open" aria-label={label} data-testid={testid} onclick={onopen}>{@render face()}</button>
{:else}
  <div class="thumb" data-testid={testid} role="img" aria-label={label}>{@render face()}</div>
{/if}

<style>
  .thumb {
    position: relative;
    aspect-ratio: 4 / 3;
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    box-shadow: inset 0 0 0 1px var(--border);
    overflow: hidden;
  }
  .open {
    display: block;
    width: 100%;
    padding: 0;
    border: 0;
    cursor: zoom-in;
    font: inherit;
  }
  .open:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
  .open:hover {
    box-shadow: inset 0 0 0 1px var(--control-border);
  }
  img {
    width: 100%;
    height: 100%;
    object-fit: cover;
    display: block;
  }
  .fail {
    position: absolute;
    inset: 0;
    display: grid;
    place-items: center;
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .play {
    position: absolute;
    left: var(--space-1);
    bottom: var(--space-1);
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    padding: 0 var(--space-2);
    height: 20px;
    border-radius: var(--radius-pill);
    background: #0f1a21;
    color: #f3eedc;
    font: var(--text-xs);
  }
</style>
