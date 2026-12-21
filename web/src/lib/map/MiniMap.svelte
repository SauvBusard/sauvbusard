<script lang="ts">
  import * as maplibregl from 'maplibre-gl';
  import workerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import { onMount } from 'svelte';
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { boundsOfPoints, cellBounds, cellRing, DEFAULT_GRID_M } from './geo';
  import { INK, nestPaint, speciesPaint } from './palette';
  import { basemapStyle } from './style';

  let {
    lat,
    lon,
    precision = 'exact',
    kind = 'nest',
    code = 'suspected',
    gridM = DEFAULT_GRID_M,
    label,
    height = 180,
  }: {
    lat: number;
    lon: number;
    precision?: 'exact' | 'blurred';
    kind?: 'nest' | 'observation';
    code?: string;
    gridM?: number;
    label?: string;
    height?: number;
  } = $props();

  maplibregl.setWorkerUrl(workerUrl);

  let host = $state<HTMLDivElement>();
  let map: maplibregl.Map | undefined;
  let marker: maplibregl.Marker | undefined;
  let ready = $state(false);

  const theme = $derived(resolvedTheme());
  const exact = $derived(precision === 'exact');
  const description = $derived(label ?? (exact ? 'Position exacte' : `Zone d’environ ${Math.round(gridM / 1000)} km, position exacte masquée`));

  function markElement(): HTMLElement {
    const el = document.createElement('div');
    el.className = 'sb-mini-mark';
    if (kind === 'nest') {
      const p = nestPaint(code, theme);
      const hollow = p.shape.startsWith('hollow');
      el.innerHTML = `<svg width="26" height="26" viewBox="0 0 16 16" aria-hidden="true"><rect x="2.5" y="2.5" width="11" height="11" rx="3" fill="${hollow ? 'var(--surface)' : p.fill}" stroke="${p.stroke}" stroke-width="${hollow ? 2 : 1.4}"${p.shape === 'hollow-dashed' ? ' stroke-dasharray="2.4 1.8"' : ''}/></svg>`;
      el.style.filter = 'drop-shadow(0 1px 2px rgba(15,26,33,.45))';
    } else {
      const color = speciesPaint(code, theme);
      el.innerHTML = `<svg width="22" height="22" viewBox="0 0 22 22" aria-hidden="true"><circle cx="11" cy="11" r="7" fill="${color}" stroke="#fff" stroke-width="2.5"/></svg>`;
      el.style.filter = 'drop-shadow(0 1px 2px rgba(15,26,33,.45))';
    }
    return el;
  }

  function cellFeature(): GeoJSON.Feature<GeoJSON.Polygon> {
    return { type: 'Feature', properties: {}, geometry: { type: 'Polygon', coordinates: [cellRing(lat, lon, gridM)] } };
  }

  function draw() {
    const m = map;
    if (!m) return;
    marker?.remove();
    marker = undefined;
    for (const id of ['cell-fill', 'cell-line']) if (m.getLayer(id)) m.removeLayer(id);
    if (m.getSource('cell')) m.removeSource('cell');
    if (exact) {
      marker = new maplibregl.Marker({ element: markElement(), anchor: 'center' }).setLngLat([lon, lat]).addTo(m);
      m.jumpTo({ center: [lon, lat], zoom: 14 });
    } else {
      const color = theme === 'dark' ? '#F3EEDC' : INK;
      m.addSource('cell', { type: 'geojson', data: cellFeature() });
      m.addLayer({ id: 'cell-fill', type: 'fill', source: 'cell', paint: { 'fill-color': color, 'fill-opacity': 0.1 } });
      m.addLayer({ id: 'cell-line', type: 'line', source: 'cell', paint: { 'line-color': color, 'line-width': 2, 'line-dasharray': [3, 2] } });
      const [w, s, e, n] = cellBounds(lat, lon, gridM);
      const box = boundsOfPoints([
        { lat: s, lon: w },
        { lat: n, lon: e },
      ]);
      if (box) m.fitBounds([[box[0], box[1]], [box[2], box[3]]], { padding: 28, duration: 0, maxZoom: 13 });
    }
  }

  onMount(() => {
    if (!host) return;
    const m = new maplibregl.Map({
      container: host,
      style: basemapStyle('plan'),
      center: [lon, lat],
      zoom: 13,
      interactive: false,
      attributionControl: { compact: true },
      canvasContextAttributes: { preserveDrawingBuffer: true },
    });
    map = m;
    m.once('load', () => {
      ready = true;
      draw();
    });
    const ro = new ResizeObserver(() => m.resize());
    ro.observe(host);
    return () => {
      ro.disconnect();
      m.remove();
      map = undefined;
      marker = undefined;
    };
  });

  $effect(() => {
    void lat;
    void lon;
    void precision;
    void kind;
    void code;
    void gridM;
    void theme;
    if (ready) draw();
  });
</script>

<div class="mini" style:height="{height}px" role="img" aria-label={description} data-testid="minimap" data-precision={precision} data-ready={ready}>
  <div class="host" bind:this={host}></div>
  {#if !exact}<span class="note">Position floutée</span>{/if}
</div>

<style>
  .mini {
    position: relative;
    border-radius: var(--radius-card);
    box-shadow: inset 0 0 0 1px var(--border);
    overflow: hidden;
    background: var(--surface-muted);
  }
  .host {
    position: absolute;
    inset: 0;
  }
  .note {
    position: absolute;
    left: var(--space-2);
    top: var(--space-2);
    padding: 0 var(--space-2);
    border-radius: var(--radius-pill);
    background: var(--surface);
    color: var(--text);
    font: var(--text-xs);
    line-height: 20px;
    box-shadow: inset 0 0 0 1px var(--border);
  }
  .host :global(.maplibregl-ctrl-attrib) {
    font-size: 10px;
  }
</style>
