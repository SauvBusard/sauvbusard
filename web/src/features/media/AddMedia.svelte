<script lang="ts">
  import { onMount } from 'svelte';
  import { invalidate } from '../../lib/data';
  import { MediaDropzone, MediaQueue, remainingFor } from '../../lib/media';
  import type { MediaParent } from '../../lib/media';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { loadFullReference, type FullReference } from '../entry/refdata';
  import { TID } from './testids';

  let {
    parent,
    existing,
    onuploaded,
  }: {
    parent: MediaParent;
    existing: { photos: number; videos: number };
    onuploaded?: () => void;
  } = $props();

  let ref = $state<FullReference | null>(null);
  let scope = $state<HTMLElement>();
  let sending = $state(false);
  let banner = $state<string | null>(null);

  const remaining = $derived(remainingFor(parent.type, existing, ref?.media_limits));
  const queue = new MediaQueue({
    remaining: () => remaining,
    photoMax: () => (parent.type === 'observation' ? ref?.media_limits.photo_max_per_observation : ref?.media_limits.photo_max_per_nest) ?? 6,
  });

  onMount(() => {
    void loadFullReference().then((r) => (ref = r));
    return () => queue.dispose();
  });

  async function send() {
    if (sending) return;
    banner = null;
    sending = true;
    try {
      await queue.settled();
      const { uploaded, failed } = await queue.uploadAll(parent);
      if (uploaded) {
        await invalidate(parent.type === 'observation' ? 'observations' : 'nests');
        onuploaded?.();
      }
      if (failed) banner = `${failed} média${failed > 1 ? 's n’ont' : ' n’a'} pas pu être envoyé${failed > 1 ? 's' : ''}. Corrigez puis réessayez.`;
      else {
        queue.clear();
        toast(uploaded > 1 ? 'Médias ajoutés' : 'Média ajouté', { tone: 'success' });
      }
    } finally {
      sending = false;
    }
  }
</script>

<div class="add" bind:this={scope} data-testid={TID.add.root}>
  {#if banner}<Banner tone="error" ondismiss={() => (banner = null)}>{banner}</Banner>{/if}
  {#if ref}
    <MediaDropzone {queue} {remaining} limits={ref.media_limits} {scope} label="Ajouter des médias" />
    {#if queue.items.length}
      <div class="bar">
        <Button size="sm" variant="primary" loading={sending} disabled={!queue.readyCount && !queue.busy} onclick={send} testid={TID.add.send}>Envoyer</Button>
      </div>
    {/if}
  {/if}
</div>

<style>
  .add {
    display: grid;
    gap: var(--space-3);
  }
  .bar {
    display: flex;
    gap: var(--space-2);
  }
</style>
