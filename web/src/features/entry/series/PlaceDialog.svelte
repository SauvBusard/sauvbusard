<script lang="ts">
  import type { Component } from 'svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import Dialog from '../../../lib/ui/Dialog.svelte';
  import { TID } from '../testids';
  import { isBlank, parseNumber, type SeriesRow } from './series';

  let {
    open = $bindable(false),
    rows,
    targets,
    onplace,
  }: {
    open?: boolean;
    rows: SeriesRow[];
    targets: number[];
    onplace: (index: number, point: { lat: number; lon: number }) => void;
  } = $props();

  type MapProps = {
    value?: { lat: number; lon: number } | null;
    onpick: (point: { lat: number; lon: number }) => void;
    markers?: { id: string; lat: number; lon: number; label?: string; tone?: 'muted' | 'primary' }[];
    testid?: string;
    height?: string;
  };
  let PointMap = $state<Component<MapProps> | null>(null);
  let queue = $state<number[]>([]);

  $effect(() => {
    if (!open) return;
    queue = [...targets];
    void import('../PointMap.svelte').then((m) => (PointMap = m.default as unknown as Component<MapProps>));
  });

  const current = $derived(queue[0] ?? null);
  const markers = $derived(
    rows.flatMap((r, i) => {
      const lat = parseNumber(r.cells.lat);
      const lon = parseNumber(r.cells.lon);
      if (isBlank(r) || lat === null || lon === null) return [];
      return [{ id: r.id, lat, lon, label: String(i + 1), tone: 'primary' as const }];
    }),
  );

  function pick(point: { lat: number; lon: number }) {
    if (current === null) return;
    onplace(current, { lat: Math.round(point.lat * 1e5) / 1e5, lon: Math.round(point.lon * 1e5) / 1e5 });
    queue = queue.slice(1);
    if (!queue.length) open = false;
  }
</script>

<Dialog bind:open title="Placer sur la carte" width={880} testid={TID.series.placeDialog}>
  <p class="hint" aria-live="polite">
    {#if current !== null}Ligne {current + 1} : cliquez sur la carte pour la placer ({targets.length - queue.length + 1} sur {targets.length}).{:else}Toutes les lignes sont placées.{/if}
  </p>
  <div class="map">
    {#if PointMap}
      <PointMap value={null} onpick={pick} {markers} testid={TID.series.placeMap} height="100%" />
    {/if}
  </div>
  {#snippet footer()}
    <Button variant="primary" onclick={() => (open = false)} testid={TID.series.placeDone}>Terminer</Button>
  {/snippet}
</Dialog>

<style>
  .hint {
    margin: 0 0 var(--space-3);
    font: var(--text-md);
  }
  .map {
    height: min(56vh, 520px);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    overflow: hidden;
  }
</style>
