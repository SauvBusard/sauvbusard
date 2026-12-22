<script lang="ts">
  import type { Feature, FeatureCollection, Geometry, Position } from 'geojson';
  import { formatInt } from '../../lib/ui/format';
  import { TID } from './testids';

  let {
    geo,
    byDepartement,
    cells,
    gridKm = 5,
    season,
  }: {
    geo: FeatureCollection | null;
    byDepartement: Map<string, number>;
    cells: { lon: number; lat: number; n: number }[];
    gridKm?: number;
    season: number | null;
  } = $props();

  const SCALE = [1, 2, 3, 4, 5].map((i) => `var(--seq-${i})`);
  const W = 640;
  const H = 400;

  function rings(g: Geometry): Position[][] {
    if (g.type === 'Polygon') return g.coordinates;
    if (g.type === 'MultiPolygon') return g.coordinates.flat();
    return [];
  }

  const view = $derived.by(() => {
    const features = (geo?.features ?? []) as Feature[];
    const codes = new Set(byDepartement.size ? byDepartement.keys() : ['54', '55', '88']);
    let [minX, minY, maxX, maxY] = [Infinity, Infinity, -Infinity, -Infinity];
    for (const f of features) {
      if (!codes.has(String(f.properties?.code))) continue;
      for (const ring of rings(f.geometry)) for (const [x, y] of ring as [number, number][]) {
        minX = Math.min(minX, x);
        maxX = Math.max(maxX, x);
        minY = Math.min(minY, y);
        maxY = Math.max(maxY, y);
      }
    }
    if (!Number.isFinite(minX)) return null;
    const k = Math.cos((((minY + maxY) / 2) * Math.PI) / 180);
    const spanX = (maxX - minX) * k;
    const spanY = maxY - minY;
    const scale = Math.min(W / (spanX * 1.5), H / (spanY * 1.25));
    const cx = ((minX + maxX) / 2) * k;
    const cy = (minY + maxY) / 2;
    const project = (lon: number, lat: number): [number, number] => [W / 2 + (lon * k - cx) * scale, H / 2 - (lat - cy) * scale];
    const max = Math.max(1, ...byDepartement.values());
    const shapes = features.map((f) => {
      const code = String(f.properties?.code ?? '');
      const n = byDepartement.get(code) ?? 0;
      let sx = 0;
      let sy = 0;
      let count = 0;
      const d = rings(f.geometry)
        .map((ring) =>
          (ring as [number, number][])
            .map(([x, y], i) => {
              const [px, py] = project(x, y);
              if (i % 4 === 0) {
                sx += px;
                sy += py;
                count++;
              }
              return `${i ? 'L' : 'M'}${px.toFixed(1)} ${py.toFixed(1)}`;
            })
            .join('') + 'Z',
        )
        .join('');
      const cls = n ? Math.min(4, Math.floor((n / max) * 4.999)) : -1;
      return { code, name: String(f.properties?.name ?? code), n, d, fill: cls < 0 ? null : SCALE[cls]!, cx: sx / count, cy: sy / count, focus: codes.has(code) };
    });
    const cellPx = (gridKm / 111.32) * scale;
    const squares = cells.map((c) => {
      const [x, y] = project(c.lon, c.lat);
      return { x: x - cellPx / 2, y: y - cellPx / 2, n: c.n };
    });
    return { shapes, squares, cellPx, max };
  });
</script>

<figure class="map" data-testid={TID.home.map} data-feature-count={cells.length} data-blurred-count={cells.length}>
  {#if view}
    <svg viewBox="0 0 {W} {H}" role="img" aria-labelledby="home-map-title home-map-desc">
      <title id="home-map-title">Observations de la saison {season ?? ''} par département</title>
      <desc id="home-map-desc">
        {[...byDepartement].map(([code, n]) => `${code} : ${n}`).join(', ')}
      </desc>
      <g class="deps">
        {#each view.shapes as s (s.code)}
          <path d={s.d} class={{ data: !!s.fill, focus: s.focus }} style:fill={s.fill ?? undefined}><title>{s.name} : {formatInt(s.n)} observation{s.n > 1 ? 's' : ''}</title></path>
        {/each}
      </g>
      <g class="cells">
        {#each view.squares as q, i (i)}
          <rect x={q.x} y={q.y} width={view.cellPx} height={view.cellPx} />
        {/each}
      </g>
      <g class="labels">
        {#each view.shapes.filter((s) => s.focus) as s (s.code)}
          <text x={s.cx} y={s.cy}>{s.code}</text>
        {/each}
      </g>
    </svg>
    <figcaption>
      <span class="legend" aria-hidden="true">
        {#each SCALE as c (c)}<i style:background={c}></i>{/each}
      </span>
      <span>Observations par département (0 à {formatInt(view.max)})</span>
      <span class="cell-key"><i></i>Maille de {gridKm} km avec observation</span>
    </figcaption>
  {:else}
    <div class="empty" aria-hidden="true"></div>
  {/if}
</figure>

<style>
  .map {
    --seq-1: #eaf2e6;
    --seq-2: #bfd9c3;
    --seq-3: #8cbba0;
    --seq-4: #4f8f74;
    --seq-5: #14503f;
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  svg {
    width: 100%;
    height: auto;
    aspect-ratio: 640 / 400;
    border-radius: var(--radius-control);
    background: color-mix(in srgb, var(--info-surface) 60%, var(--surface));
  }
  .deps path {
    fill: var(--surface-muted);
    stroke: var(--border);
    stroke-width: 0.8;
  }
  .deps path.focus {
    stroke: var(--text-muted);
    stroke-width: 1.2;
  }
  .deps path:hover {
    stroke: var(--text);
    stroke-width: 1.5;
  }
  .cells rect {
    fill: var(--accent);
    fill-opacity: 0.85;
    stroke: #0f1a21;
    stroke-width: 0.8;
  }
  .labels text {
    font: 600 11px var(--font-sans);
    fill: var(--text);
    text-anchor: middle;
    dominant-baseline: middle;
    paint-order: stroke;
    stroke: color-mix(in srgb, var(--surface) 80%, transparent);
    stroke-width: 3px;
    pointer-events: none;
  }
  figcaption {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2) var(--space-4);
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .legend {
    display: inline-flex;
  }
  .legend i {
    width: 18px;
    height: 10px;
  }
  .cell-key {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
  }
  .cell-key i {
    width: 10px;
    height: 10px;
    background: var(--accent);
    border: 1px solid #0f1a21;
  }
  .empty {
    aspect-ratio: 640 / 400;
    background: var(--surface-muted);
    border-radius: var(--radius-control);
  }
  :global([data-theme='dark']) .map {
    --seq-1: #1f3a33;
    --seq-2: #24574a;
    --seq-3: #2f7a63;
    --seq-4: #45a07f;
    --seq-5: #7fd0ad;
  }
</style>
