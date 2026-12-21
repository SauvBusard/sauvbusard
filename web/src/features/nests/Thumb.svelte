<script lang="ts">
  import { config } from '../../app/config';
  import { authorizedFetch } from '../../lib/session/index.svelte';

  let { url, alt, size = 72, testid }: { url: string; alt: string; size?: number; testid?: string } = $props();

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

<span class="thumb" style:width="{size}px" style:height="{size}px" data-testid={testid}>
  {#if src}<img {src} {alt} />{:else if failed}<span class="miss">Indisponible</span>{/if}
</span>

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
