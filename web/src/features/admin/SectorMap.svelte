<script lang="ts">
  import { boundsOf, centroid, pathOf, projector, type Polygon } from './geojson';

  interface Shape {
    id: string;
    name: string;
    geometry: Polygon;
  }

  let {
    shapes,
    preview = [],
    selected = null,
    onselect,
    testid,
    label = 'Carte des secteurs',
    compact = false,
  }: {
    shapes: Shape[];
    preview?: Shape[];
    selected?: string | null;
    onselect?: (id: string) => void;
    testid?: string;
    label?: string;
    compact?: boolean;
  } = $props();

  const W = 640;
  const H = 420;

  const view = $derived.by(() => {
    const all = [...shapes, ...preview];
    const bounds = boundsOf(all.map((s) => s.geometry));
    if (!bounds) return null;
    const project = projector(bounds, W, H);
    const draw = (list: Shape[]) =>
      list.map((s) => {
        const [cx, cy] = centroid(s.geometry, project);
        return { ...s, d: pathOf(s.geometry, project), cx, cy };
      });
    return { sectors: draw(shapes), previews: draw(preview) };
  });
</script>

<div class={["map", { compact }]} data-testid={testid}>
  {#if view}
    <svg viewBox="0 0 {W} {H}" role="group" aria-label={label}>
      {#each view.sectors as s (s.id)}
        <path
          d={s.d}
          class={['sector', { selected: selected === s.id, dim: preview.length > 0 }]}
          role="button"
          tabindex="0"
          aria-label={s.name}
          aria-pressed={selected === s.id}
          onclick={() => onselect?.(s.id)}
          onkeydown={(e) => {
            if (e.key === 'Enter' || e.key === ' ') {
              e.preventDefault();
              onselect?.(s.id);
            }
          }}
        />
      {/each}
      {#each view.previews as s (s.id)}
        <path d={s.d} class="preview" />
      {/each}
      {#each [...view.sectors, ...view.previews] as s (s.id)}
        <text x={s.cx} y={s.cy} text-anchor="middle" dominant-baseline="middle" class="name">{s.name}</text>
      {/each}
    </svg>
  {:else}
    <p class="empty muted">Aucun secteur à afficher.</p>
  {/if}
</div>

<style>
  .map {
    background: var(--surface-muted);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    overflow: hidden;
  }
  svg {
    display: block;
    width: 100%;
    height: auto;
    max-height: 400px;
  }
  .sector {
    fill: color-mix(in srgb, var(--primary) 16%, transparent);
    stroke: var(--primary);
    stroke-width: 1.5;
    stroke-linejoin: round;
    cursor: pointer;
  }
  .sector:hover {
    fill: color-mix(in srgb, var(--primary) 26%, transparent);
  }
  .sector.selected {
    fill: color-mix(in srgb, var(--primary) 38%, transparent);
    stroke-width: 2.5;
  }
  .sector.dim {
    opacity: 0.55;
  }
  .sector:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
  .preview {
    fill: color-mix(in srgb, var(--info) 22%, transparent);
    stroke: var(--info);
    stroke-width: 2;
    stroke-dasharray: 6 4;
    pointer-events: none;
  }
  .name {
    font: 600 12px var(--font-sans);
    fill: var(--text);
    paint-order: stroke;
    stroke: var(--surface-muted);
    stroke-width: 3px;
    pointer-events: none;
  }
  .compact svg {
    max-height: 280px;
  }
  .empty {
    padding: var(--space-8);
    text-align: center;
  }
</style>
