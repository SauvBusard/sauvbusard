<script lang="ts">
  import * as maplibregl from 'maplibre-gl';
  import workerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import { onMount } from 'svelte';
  import { config } from '../../app/config';

  type Point = { lat: number; lon: number };
  type Mark = { id: string; lat: number; lon: number; label?: string; tone?: 'muted' | 'primary' };

  let {
    value = null,
    onpick,
    markers = [],
    testid,
    height = '100%',
    label = 'Carte de pointage',
  }: {
    value?: Point | null;
    onpick: (point: Point) => void;
    markers?: Mark[];
    testid?: string;
    height?: string;
    label?: string;
  } = $props();

  maplibregl.setWorkerUrl(workerUrl);

  const BLANK: maplibregl.StyleSpecification = {
    version: 8,
    sources: {},
    layers: [{ id: 'bg', type: 'background', paint: { 'background-color': '#e9e6dc' } }],
  };

  let container = $state<HTMLDivElement>();
  let map: maplibregl.Map | undefined;
  let pin: maplibregl.Marker | undefined;
  let others: maplibregl.Marker[] = [];
  let styleFailed = $state(false);
  let ready = $state(false);

  const round = (n: number) => Math.round(n * 1e5) / 1e5;

  function placePin(point: Point | null) {
    if (!map) return;
    if (!point) {
      pin?.remove();
      pin = undefined;
      return;
    }
    if (!pin) {
      const el = document.createElement('div');
      el.className = 'sb-pin';
      pin = new maplibregl.Marker({ element: el, draggable: true, anchor: 'bottom' }).setLngLat([point.lon, point.lat]).addTo(map);
      pin.on('dragend', () => {
        const at = pin!.getLngLat();
        onpick({ lat: round(at.lat), lon: round(at.lng) });
      });
    } else pin.setLngLat([point.lon, point.lat]);
  }

  function drawMarkers(list: Mark[]) {
    if (!map) return;
    for (const m of others) m.remove();
    others = list.map((mark) => {
      const el = document.createElement('div');
      el.className = `sb-mark ${mark.tone ?? 'muted'}`;
      if (mark.label) el.title = mark.label;
      return new maplibregl.Marker({ element: el }).setLngLat([mark.lon, mark.lat]).addTo(map!);
    });
  }

  onMount(() => {
    if (!container) return;
    const m = new maplibregl.Map({
      container,
      style: config.mapStyleUrl,
      center: value ? [value.lon, value.lat] : [5.95, 48.7],
      zoom: value ? 13 : 7.5,
      attributionControl: { compact: true },
    });
    m.addControl(new maplibregl.NavigationControl({ showCompass: false }), 'top-right');
    m.on('load', () => (ready = true));
    m.on('error', () => {
      if (!m.isStyleLoaded() && !styleFailed) {
        styleFailed = true;
        m.setStyle(BLANK);
      }
    });
    m.on('click', (event) => onpick({ lat: round(event.lngLat.lat), lon: round(event.lngLat.lng) }));
    map = m;
    placePin(value);
    drawMarkers(markers);
    return () => {
      m.remove();
      map = undefined;
      pin = undefined;
      others = [];
    };
  });

  $effect(() => {
    const point = value;
    placePin(point);
    if (point && map) {
      const bounds = map.getBounds();
      if (!bounds.contains([point.lon, point.lat])) map.easeTo({ center: [point.lon, point.lat], zoom: Math.max(map.getZoom(), 12), duration: 0 });
    }
  });

  $effect(() => {
    drawMarkers(markers);
  });
</script>

<div class="wrap" style:height>
  <div class="map" bind:this={container} role="application" aria-label={label} data-testid={testid} data-ready={ready} data-basemap={styleFailed ? 'blank' : 'tiles'}></div>
  {#if styleFailed}<p class="note">Fond de carte indisponible : le pointage reste possible.</p>{/if}
</div>

<style>
  .wrap {
    position: relative;
    min-height: 220px;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    overflow: hidden;
  }
  .map {
    position: absolute;
    inset: 0;
    cursor: crosshair;
  }
  .note {
    position: absolute;
    inset-inline-start: var(--space-2);
    inset-block-end: var(--space-2);
    margin: 0;
    padding: 2px var(--space-2);
    background: var(--surface);
    border-radius: var(--radius-control);
    color: var(--text-muted);
    font: var(--text-xs);
    pointer-events: none;
  }
  :global(.sb-pin) {
    width: 22px;
    height: 30px;
    background: var(--primary-fill, #14503f);
    clip-path: path('M11 30 C11 30 0 18 0 11 A11 11 0 1 1 22 11 C22 18 11 30 11 30 Z');
    cursor: grab;
  }
  :global(.sb-pin::after) {
    content: '';
    position: absolute;
    inset-inline-start: 7px;
    inset-block-start: 7px;
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: #fff;
  }
  :global(.sb-mark) {
    width: 10px;
    height: 10px;
    border-radius: 50%;
    border: 2px solid #fff;
    background: #6b7f8a;
    box-shadow: 0 0 0 1px rgb(15 26 33 / 0.35);
  }
  :global(.sb-mark.primary) {
    background: var(--primary-fill, #14503f);
  }
</style>
