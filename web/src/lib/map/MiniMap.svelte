<script lang="ts">
  import * as maplibregl from 'maplibre-gl';
  import workerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import { onMount } from 'svelte';
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { nestPaint, speciesPaint } from './palette';
  import { basemapStyle } from './style';

  let {
    lat,
    lon,
    kind = 'nest',
    code = 'suspected',
    label,
    height = 180,
  }: {
    lat: number;
    lon: number;
    kind?: 'nest' | 'observation';
    code?: string;
    label?: string;
    height?: number;
  } = $props();

  maplibregl.setWorkerUrl(workerUrl);

  let host = $state<HTMLDivElement>();
  let map: maplibregl.Map | undefined;
  let marker: maplibregl.Marker | undefined;
  let ready = $state(false);

  const theme = $derived(resolvedTheme());
  const description = $derived(label ?? 'Position exacte');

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

  function draw() {
    const m = map;
    if (!m) return;
    marker?.remove();
    marker = new maplibregl.Marker({ element: markElement(), anchor: 'center' }).setLngLat([lon, lat]).addTo(m);
    m.jumpTo({ center: [lon, lat], zoom: 14 });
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
    void kind;
    void code;
    void theme;
    if (ready) draw();
  });
</script>

<div class="mini" style:height="{height}px" role="img" aria-label={description} data-testid="minimap" data-ready={ready}>
  <div class="host" bind:this={host}></div>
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
  .host :global(.maplibregl-ctrl-attrib) {
    font-size: 10px;
  }
</style>
