<script lang="ts">
  import * as maplibregl from 'maplibre-gl';
  import workerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import { onMount } from 'svelte';
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { marker as markerFor, markerSvg } from './pictos';
  import { basemapStyle } from './style';

  let {
    lat,
    lon,
    kind = 'nest',
    code = 'suspected',
    species,
    label,
    height = 180,
  }: {
    lat: number;
    lon: number;
    kind?: 'nest' | 'observation';
    code?: string;
    species?: string;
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
    el.innerHTML = markerSvg(markerFor(kind, code, theme, species), 34);
    el.style.filter = 'drop-shadow(0 1px 2px rgba(15,26,33,.45))';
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
    void species;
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
