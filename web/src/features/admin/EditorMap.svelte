<script lang="ts">
  import * as maplibregl from 'maplibre-gl';
  import type { Feature, FeatureCollection, Geometry as GeoGeometry } from 'geojson';
  import workerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import { onMount, untrack } from 'svelte';
  import { config } from '../../app/config';
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { boundsOfPoints } from '../../lib/map/geo';
  import { basemapStyle, BLANK_STYLE } from '../../lib/map/style';
  import type { Basemap } from '../../lib/map/types';
  import { canClose, edges, pointLabel, type Geometry, type Pt, type Shape } from './zone';

  interface Other {
    id: string;
    name: string;
    geometry: Geometry;
  }

  let {
    others,
    zone,
    shapes,
    drawing,
    basemap,
    fitKey,
    ondraw,
    onmove,
    oninsert,
    onremove,
    onclose,
    testid,
  }: {
    others: Other[];
    zone: Geometry | null;
    shapes: Shape[];
    drawing: boolean;
    basemap: Basemap;
    fitKey: number;
    ondraw: (pt: Pt) => void;
    onmove: (si: number, pi: number, pt: Pt) => void;
    oninsert: (si: number, after: number, pt: Pt) => void;
    onremove: (si: number, pi: number) => void;
    onclose: () => void;
    testid?: string;
  } = $props();

  maplibregl.setWorkerUrl(workerUrl);

  type Fc = FeatureCollection<GeoGeometry, Record<string, unknown>>;
  const empty: Fc = { type: 'FeatureCollection', features: [] };

  let wrap = $state<HTMLDivElement>();
  let host = $state<HTMLDivElement>();
  let map: maplibregl.Map | undefined;
  let installed = $state(0);
  let ready = $state(false);
  let styleFailed = false;
  let vertexMarkers: maplibregl.Marker[] = [];
  let labelMarkers: maplibregl.Marker[] = [];
  let live: Shape[] | null = null;
  let refocus: string | null = null;
  let lastFit = -1;

  const theme = $derived(resolvedTheme());
  const aerial = $derived(basemap === 'ortho');
  const paint = $derived({
    zoneFill: aerial ? '#FFD166' : theme === 'dark' ? '#6FCFA6' : '#14803C',
    zoneLine: aerial ? '#FFD166' : theme === 'dark' ? '#6FCFA6' : '#0E5A2B',
    casing: aerial ? '#0F1A21' : '#FFFFFF',
    otherLine: aerial ? '#FFFFFF' : '#2F5C8F',
    otherFill: aerial ? '#FFFFFF' : '#2F5C8F',
    draw: aerial ? '#FFFFFF' : '#B4410D',
  });

  const lineOf = (s: Shape): Pt[] => (s.closed ? [...s.points, s.points[0]!] : s.points);

  function drawnFc(list: Shape[]): { fill: Fc; line: Fc; closing: Fc } {
    const fill: Fc = { type: 'FeatureCollection', features: [] };
    const line: Fc = { type: 'FeatureCollection', features: [] };
    const closing: Fc = { type: 'FeatureCollection', features: [] };
    for (const s of list) {
      if (s.points.length >= 2) line.features.push({ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: lineOf(s) } });
      if (s.closed) fill.features.push({ type: 'Feature', properties: {}, geometry: { type: 'Polygon', coordinates: [lineOf(s)] } });
      else if (s.points.length >= 3) closing.features.push({ type: 'Feature', properties: {}, geometry: { type: 'LineString', coordinates: [s.points[s.points.length - 1]!, s.points[0]!] } });
    }
    return { fill, line, closing };
  }

  function setData(id: string, data: Fc | Feature) {
    (map?.getSource(id) as maplibregl.GeoJSONSource | undefined)?.setData(data as never);
  }

  function pushDrawn(list: Shape[]) {
    const d = drawnFc(list);
    setData('drawn-fill', d.fill);
    setData('drawn-line', d.line);
    setData('drawn-closing', d.closing);
  }

  function pushStatic() {
    setData('others', {
      type: 'FeatureCollection',
      features: others.map((o) => ({ type: 'Feature', properties: { id: o.id }, geometry: o.geometry as GeoGeometry })),
    });
    setData('zone', zone ? { type: 'Feature', properties: {}, geometry: zone as GeoGeometry } : empty);
  }

  function install() {
    const m = map;
    if (!m) return;
    for (const id of ['others-fill', 'others-line', 'zone-fill', 'zone-casing', 'zone-line', 'drawn-fill', 'drawn-casing', 'drawn-line', 'drawn-closing']) {
      if (m.getLayer(id)) m.removeLayer(id);
    }
    for (const id of ['others', 'zone', 'drawn-fill', 'drawn-line', 'drawn-closing']) {
      if (m.getSource(id)) m.removeSource(id);
    }
    for (const id of ['others', 'zone', 'drawn-fill', 'drawn-line', 'drawn-closing']) m.addSource(id, { type: 'geojson', data: empty });
    m.addLayer({ id: 'others-fill', type: 'fill', source: 'others', paint: { 'fill-color': paint.otherFill, 'fill-opacity': 0.1 } });
    m.addLayer({ id: 'others-line', type: 'line', source: 'others', paint: { 'line-color': paint.otherLine, 'line-width': 2, 'line-dasharray': [3, 2] } });
    m.addLayer({ id: 'zone-fill', type: 'fill', source: 'zone', paint: { 'fill-color': paint.zoneFill, 'fill-opacity': 0.28 } });
    m.addLayer({ id: 'zone-casing', type: 'line', source: 'zone', paint: { 'line-color': paint.casing, 'line-width': 6, 'line-opacity': 0.85 } });
    m.addLayer({ id: 'zone-line', type: 'line', source: 'zone', paint: { 'line-color': paint.zoneLine, 'line-width': 3 } });
    m.addLayer({ id: 'drawn-fill', type: 'fill', source: 'drawn-fill', paint: { 'fill-color': paint.draw, 'fill-opacity': 0.12 } });
    m.addLayer({ id: 'drawn-casing', type: 'line', source: 'drawn-line', paint: { 'line-color': paint.casing, 'line-width': 5, 'line-opacity': 0.85 } });
    m.addLayer({ id: 'drawn-line', type: 'line', source: 'drawn-line', paint: { 'line-color': paint.draw, 'line-width': 2.5 } });
    m.addLayer({ id: 'drawn-closing', type: 'line', source: 'drawn-closing', paint: { 'line-color': paint.draw, 'line-width': 2, 'line-dasharray': [2, 2] } });
    installed = untrack(() => installed) + 1;
  }

  function labelElement(text: string): HTMLElement {
    const el = document.createElement('div');
    el.className = 'sb-sector-label';
    el.textContent = text;
    return el;
  }

  function ringCenter(g: Geometry): Pt | null {
    const rings: number[][] = g.type === 'Polygon' ? (g.coordinates[0] ?? []) : (g.coordinates[0]?.[0] ?? []);
    const b = boundsOfPoints(rings.map(([lon, lat]) => ({ lon: lon!, lat: lat! })));
    return b ? [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2] : null;
  }

  function drawLabels() {
    if (!map) return;
    for (const l of labelMarkers) l.remove();
    labelMarkers = [];
    for (const o of others) {
      const at = ringCenter(o.geometry);
      if (at) labelMarkers.push(new maplibregl.Marker({ element: labelElement(o.name), anchor: 'center' }).setLngLat(at).addTo(map));
    }
  }

  function pxStep(e: KeyboardEvent): number {
    return e.shiftKey ? 16 : 4;
  }

  function vertexElement(si: number, pi: number, shape: Shape): HTMLButtonElement {
    const el = document.createElement('button');
    el.type = 'button';
    const closer = !shape.closed && pi === 0 && canClose([shape]);
    el.className = `sb-vtx${closer ? ' closer' : ''}${!shape.closed && pi === shape.points.length - 1 ? ' last' : ''}`;
    el.dataset.testid = `admin.sectors.editor.vertex.${si}.${pi}`;
    el.setAttribute(
      'aria-label',
      `Forme ${si + 1}, point ${pi + 1} : ${pointLabel(shape.points[pi]!)}. ${closer ? 'Entrée pour fermer la forme. ' : ''}Flèches pour déplacer, Suppr pour retirer.`,
    );
    el.addEventListener('click', (e) => {
      e.stopPropagation();
      if (closer) onclose();
    });
    el.addEventListener('keydown', (e) => {
      if (!map) return;
      const step = pxStep(e);
      const delta: Record<string, [number, number]> = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step] };
      const d = delta[e.key];
      if (d) {
        e.preventDefault();
        const p = map.project(shape.points[pi]!);
        const at = map.unproject([p.x + d[0], p.y + d[1]]);
        refocus = `${si}.${pi}`;
        onmove(si, pi, [at.lng, at.lat]);
      } else if (e.key === 'Delete' || e.key === 'Backspace') {
        e.preventDefault();
        refocus = `${si}.${Math.max(0, pi - 1)}`;
        onremove(si, pi);
      } else if (e.key === 'Enter' && closer) {
        e.preventDefault();
        onclose();
      }
    });
    return el;
  }

  function midElement(si: number, after: number): HTMLButtonElement {
    const el = document.createElement('button');
    el.type = 'button';
    el.className = 'sb-mid';
    el.dataset.testid = `admin.sectors.editor.mid.${si}.${after}`;
    el.setAttribute('aria-label', `Insérer un point sur le côté ${after + 1} de la forme ${si + 1}`);
    el.textContent = '+';
    return el;
  }

  function drawVertices() {
    const m = map;
    if (!m) return;
    for (const v of vertexMarkers) v.remove();
    vertexMarkers = [];
    shapes.forEach((shape, si) => {
      for (const e of edges(shape)) {
        const el = midElement(si, e.after);
        el.addEventListener('click', (ev) => {
          ev.stopPropagation();
          oninsert(si, e.after, e.mid);
        });
        vertexMarkers.push(new maplibregl.Marker({ element: el, anchor: 'center' }).setLngLat(e.mid).addTo(m));
      }
      shape.points.forEach((pt, pi) => {
        const marker = new maplibregl.Marker({ element: vertexElement(si, pi, shape), anchor: 'center', draggable: true }).setLngLat(pt).addTo(m);
        marker.on('drag', () => {
          const at = marker.getLngLat();
          live = shapes.map((s, k) => (k === si ? { ...s, points: s.points.map((p, j) => (j === pi ? ([at.lng, at.lat] as Pt) : p)) } : s));
          pushDrawn(live);
        });
        marker.on('dragend', () => {
          const at = marker.getLngLat();
          live = null;
          refocus = `${si}.${pi}`;
          onmove(si, pi, [at.lng, at.lat]);
        });
        vertexMarkers.push(marker);
      });
    });
    if (refocus) {
      const target = host?.querySelector<HTMLElement>(`[data-testid="admin.sectors.editor.vertex.${refocus}"]`);
      refocus = null;
      target?.focus({ preventScroll: true });
    }
  }

  function fit() {
    const m = map;
    if (!m) return;
    const pts: { lon: number; lat: number }[] = [];
    const geoms: Geometry[] = [...(zone ? [zone] : []), ...others.map((o) => o.geometry)];
    for (const g of geoms) {
      const polys = g.type === 'Polygon' ? [g.coordinates] : g.coordinates;
      for (const p of polys) for (const [lon, lat] of p[0] ?? []) pts.push({ lon: lon!, lat: lat! });
    }
    for (const s of shapes) for (const [lon, lat] of s.points) pts.push({ lon, lat });
    const b = boundsOfPoints(pts);
    if (!b) return;
    const duration = config.qa || document.documentElement.dataset.motion === 'reduce' ? 0 : 400;
    m.fitBounds([[b[0], b[1]], [b[2], b[3]]], { padding: 48, maxZoom: 14, duration });
  }

  let appliedBasemap: Basemap | null = null;

  export function center(): Pt {
    const c = map?.getCenter();
    return c ? [c.lng, c.lat] : [6.0, 48.6];
  }

  onMount(() => {
    if (!host || !wrap) return;
    const m = new maplibregl.Map({
      container: host,
      style: basemapStyle(basemap),
      center: [6.0, 48.6],
      zoom: 7.4,
      dragRotate: false,
      pitchWithRotate: false,
      doubleClickZoom: false,
      attributionControl: { compact: true },
      canvasContextAttributes: { preserveDrawingBuffer: true },
      maxZoom: 18,
    });
    m.touchZoomRotate.disableRotation();
    m.addControl(new maplibregl.NavigationControl({ showCompass: false }), 'top-right');
    m.addControl(new maplibregl.ScaleControl({ unit: 'metric', maxWidth: 110 }), 'bottom-left');
    map = m;
    appliedBasemap = basemap;
    m.on('style.load', () => {
      install();
      ready = true;
    });
    m.on('error', () => {
      if (!styleFailed && !m.isStyleLoaded()) {
        styleFailed = true;
        m.setStyle(BLANK_STYLE, { diff: false });
      }
    });
    m.on('click', (e) => {
      const target = e.originalEvent.target as HTMLElement | null;
      if (target?.closest('.sb-vtx, .sb-mid') || !drawingNow) return;
      ondraw([e.lngLat.lng, e.lngLat.lat]);
    });
    const ro = new ResizeObserver(() => m.resize());
    ro.observe(wrap);
    if (config.qa) {
      const w = window as unknown as { __sbQa?: Record<string, unknown> };
      w.__sbQa = {
        ...w.__sbQa,
        editorMap: {
          settled: () => !m.isMoving() && m.loaded(),
          project(lng: number, lat: number) {
            const p = m.project([lng, lat]);
            const box = host!.getBoundingClientRect();
            return { x: Math.round(box.left + p.x), y: Math.round(box.top + p.y) };
          },
          jump: (lng: number, lat: number, zoom: number) => m.jumpTo({ center: [lng, lat], zoom }),
        },
      };
    }
    return () => {
      ro.disconnect();
      m.remove();
      map = undefined;
      vertexMarkers = [];
      labelMarkers = [];
    };
  });

  let drawingNow = false;
  $effect(() => {
    drawingNow = drawing;
    const canvas = map?.getCanvas();
    if (canvas) canvas.style.cursor = drawing ? 'crosshair' : '';
  });

  $effect(() => {
    void installed;
    void others;
    void zone;
    void paint;
    if (installed) {
      pushStatic();
      pushDrawn(untrack(() => shapes));
    }
  });
  $effect(() => {
    void installed;
    const list = shapes;
    if (installed) {
      pushDrawn(list);
      drawVertices();
    }
  });
  $effect(() => {
    void others;
    void ready;
    if (ready) drawLabels();
  });
  $effect(() => {
    const next = basemap;
    if (!map || appliedBasemap === null || appliedBasemap === next) return;
    appliedBasemap = next;
    installed = 0;
    map.setStyle(basemapStyle(next), { diff: false });
  });
  $effect(() => {
    const key = fitKey;
    if (!ready || key === lastFit) return;
    lastFit = key;
    untrack(fit);
  });
</script>

<div class="wrap" bind:this={wrap} role="region" aria-label="Carte du secteur" data-testid={testid} data-basemap={basemap} data-drawing={drawing} data-ready={installed > 0}>
  <div class="host" bind:this={host}></div>
</div>

<style>
  .wrap {
    position: relative;
    min-height: 420px;
    height: 100%;
    border-radius: var(--radius-card);
    box-shadow: inset 0 0 0 1px var(--border);
    overflow: hidden;
    background: var(--surface-muted);
  }
  .host {
    position: absolute;
    inset: 0;
  }
  .wrap :global(.maplibregl-ctrl-attrib) {
    font-size: 10px;
  }
  .wrap :global(.sb-vtx) {
    width: 18px;
    height: 18px;
    padding: 0;
    border-radius: 50%;
    border: 3px solid #b4410d;
    background: #fff;
    cursor: grab;
    box-shadow: 0 1px 3px rgba(15, 26, 33, 0.5);
  }
  .wrap[data-basemap='ortho'] :global(.sb-vtx) {
    border-color: #0f1a21;
  }
  .wrap :global(.sb-vtx.closer) {
    background: #b4410d;
    border-color: #fff;
    outline: 2px solid #b4410d;
    width: 22px;
    height: 22px;
  }
  .wrap :global(.sb-vtx:focus-visible) {
    outline: 3px solid var(--focus);
    outline-offset: 2px;
  }
  .wrap :global(.sb-mid) {
    width: 16px;
    height: 16px;
    padding: 0;
    border-radius: 50%;
    border: 1px solid #b4410d;
    background: rgba(255, 255, 255, 0.85);
    color: #b4410d;
    font: 700 13px/13px var(--font-sans);
    text-align: center;
    cursor: copy;
    opacity: 0.8;
  }
  .wrap :global(.sb-mid:hover),
  .wrap :global(.sb-mid:focus-visible) {
    opacity: 1;
    background: #fff;
  }
  .wrap :global(.sb-mid:focus-visible) {
    outline: 3px solid var(--focus);
    outline-offset: 2px;
  }
  .wrap :global(.sb-sector-label) {
    font: 600 12px var(--font-sans);
    color: #0f1a21;
    background: rgba(255, 255, 255, 0.82);
    padding: 1px 6px;
    border-radius: 4px;
    pointer-events: none;
    white-space: nowrap;
  }
</style>
