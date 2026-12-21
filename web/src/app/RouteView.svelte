<script lang="ts">
  import type { Component } from 'svelte';
  import ErrorState from '../lib/ui/ErrorState.svelte';
  import Skeleton from '../lib/ui/Skeleton.svelte';
  import type { Match } from './match';
  import { SHELL } from './testids';

  let { match, padded = true, onready }: { match: Match; padded?: boolean; onready?: () => void } = $props();
  const flush = $derived(!!match.def.flush);
  let Page = $state<Component<any> | null>(null);
  let Gate = $state<Component<any> | null>(null);
  let failed = $state(false);
  let slow = $state(false);

  $effect(() => {
    const current = match;
    Page = null;
    failed = false;
    slow = false;
    const t = setTimeout(() => (slow = true), 300);
    const gate = current.def.snapshot ? import('../lib/opendata/SnapshotGate.svelte').then((m) => m.default) : Promise.resolve(null);
    Promise.all([current.def.load(), gate])
      .then(([m, g]) => {
        if (match !== current) return;
        Gate = g as Component<any> | null;
        Page = m.default as Component<any>;
        queueMicrotask(() => onready?.());
      })
      .catch(() => (failed = true))
      .finally(() => clearTimeout(t));
    return () => clearTimeout(t);
  });
</script>

<div class={{ page: padded && !flush, flush }}>
  {#if failed}
    <ErrorState title="Impossible de charger cette page" message="Vérifiez votre connexion puis réessayez." onretry={() => location.reload()} testid={SHELL.error} />
  {:else if Page}
    {#if Gate}
      <Gate><Page params={match.params} /></Gate>
    {:else}
      <Page params={match.params} />
    {/if}
  {:else if slow}
    <div role="status" aria-live="polite" data-testid={SHELL.loading}>
      <span class="sr-only">Chargement…</span>
      <Skeleton variant="line" width="240px" />
      <Skeleton variant="rows" rows={6} />
    </div>
  {/if}
</div>

<style>
  .page {
    padding: var(--space-6) var(--gutter) var(--space-12);
  }
  .flush {
    height: 100%;
    min-height: 0;
  }
</style>
