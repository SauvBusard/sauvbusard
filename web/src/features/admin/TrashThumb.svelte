<script lang="ts">
  import FileTextIcon from '@lucide/svelte/icons/file-text';
  import ImageIcon from '@lucide/svelte/icons/image';
  import NotebookIcon from '@lucide/svelte/icons/notebook-pen';
  import VideoIcon from '@lucide/svelte/icons/video';
  import { apiUrl } from '../../lib/api';
  import { authorizedFetch } from '../../lib/session/index.svelte';
  import type { TrashType } from './api';

  let { url, type }: { url: string | null | undefined; type: TrashType } = $props();

  const Icon = $derived(type === 'photo' ? ImageIcon : type === 'video' ? VideoIcon : type === 'observation' ? FileTextIcon : NotebookIcon);
  let box = $state<HTMLElement>();
  let src = $state<string | null>(null);

  $effect(() => {
    if (!url || !box) return;
    let blob: string | null = null;
    let cancelled = false;
    const observer = new IntersectionObserver((entries) => {
      if (!entries.some((e) => e.isIntersecting)) return;
      observer.disconnect();
      void limited(async () => {
        if (cancelled) return;
        try {
          const response = await authorizedFetch(apiUrl(url.replace(/^\/api\/v1/, '')));
          if (!response.ok || cancelled) return;
          blob = URL.createObjectURL(await response.blob());
          if (cancelled) URL.revokeObjectURL(blob);
          else src = blob;
        } catch {
          src = null;
        }
      });
    });
    observer.observe(box);
    return () => {
      cancelled = true;
      observer.disconnect();
      if (blob) URL.revokeObjectURL(blob);
      src = null;
    };
  });
</script>

<script lang="ts" module>
  const MAX = 6;
  let running = 0;
  const queue: (() => void)[] = [];

  async function limited(task: () => Promise<void>): Promise<void> {
    if (running >= MAX) await new Promise<void>((resolve) => queue.push(resolve));
    running++;
    try {
      await task();
    } finally {
      running--;
      queue.shift()?.();
    }
  }
</script>

<span class="thumb" bind:this={box} aria-hidden="true">
  {#if src}<img {src} alt="" />{:else}<Icon size={16} strokeWidth={1.75} />{/if}
</span>

<style>
  .thumb {
    display: inline-grid;
    place-items: center;
    width: 36px;
    height: 24px;
    border-radius: 3px;
    background: var(--surface-muted);
    border: 1px solid var(--border);
    color: var(--text-muted);
    overflow: hidden;
    vertical-align: middle;
  }
  img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
</style>
