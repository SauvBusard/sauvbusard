<script lang="ts">
  import type { Component } from 'svelte';
  import type { Match } from './match';

  let { match }: { match: Match | null } = $props();
  let Page = $state<Component<any> | null>(null);
  let Gate = $state<Component<any> | null>(null);
  let failed = $state(false);

  $effect(() => {
    const current = match;
    Page = null;
    failed = false;
    if (!current) return;
    const gate = current.def.snapshot ? import('../lib/opendata/SnapshotGate.svelte').then((m) => m.default) : Promise.resolve(null);
    Promise.all([current.def.load(), gate])
      .then(([m, g]) => {
        if (match !== current) return;
        Gate = g as Component<any> | null;
        Page = m.default as Component<any>;
      })
      .catch(() => (failed = true));
  });
</script>

{#if !match}
  <h1 data-testid="app.not_found">Cet élément n'existe pas ou a été supprimé.</h1>
{:else if failed}
  <p role="alert" data-testid="app.error">Impossible de charger cette page.</p>
{:else if Page}
  {#if Gate}
    <Gate><Page params={match.params} /></Gate>
  {:else}
    <Page params={match.params} />
  {/if}
{/if}
