<script lang="ts">
  import { config } from '../../app/config';
  import { authorizedFetch } from '../../lib/session/index.svelte';

  let { url, alt, size = 72, testid, onopen }: { url: string; alt: string; size?: number; testid?: string; onopen?: (event: MouseEvent) => void } = $props();

  let src = $state<string | null>(null);
  let failed = $state(false);

  $effect(() => {
    const controller = new AbortController();
    let objectUrl: string | null = null;
    failed = false;
    src = null;
    const origin = config.apiUrl.startsWith('http') ? new URL(config.apiUrl).origin : window.location.origin;
    authorizedFetch(new URL(url, origin).toString(), { signal: controller.signal })
      .then((r) => (r.ok ? r.blob() : Promise.reject(new Error('thumb'))))
      .then((blob) => {
        objectUrl = URL.createObjectURL(blob);
        src = objectUrl;
      })
      .catch(() => {
        if (!controller.signal.aborted) failed = true;
      });
    return () => {
      controller.abort();
      if (objectUrl) URL.revokeObjectURL(objectUrl);
    };
  });
</script>

{#snippet face()}
  {#if src}<img {src} alt={onopen ? '' : alt} />{:else if failed}<span class="miss">Indisponible</span>{/if}
{/snippet}

{#if onopen}
  <button type="button" class="thumb open" style:width="{size}px" style:height="{size}px" aria-label={alt} data-testid={testid} onclick={onopen}>{@render face()}</button>
{:else}
  <span class="thumb" style:width="{size}px" style:height="{size}px" data-testid={testid}>{@render face()}</span>
{/if}

<style>
  .thumb {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    flex: none;
    overflow: hidden;
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    box-shadow: inset 0 0 0 1px var(--border);
  }
  .open {
    padding: 0;
    border: 0;
    cursor: zoom-in;
  }
  .open:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
  img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
  .miss {
    font: var(--text-xs);
    color: var(--text-muted);
    text-align: center;
  }
</style>
