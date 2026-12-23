<script lang="ts">
  import * as maplibregl from 'maplibre-gl';
  import type { ExpressionSpecification } from 'maplibre-gl';
  import type { Feature, FeatureCollection, Geometry } from 'geojson';
  import workerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import { onMount, untrack } from 'svelte';
  import { config } from '../../app/config';
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { canvasToBlob, downloadBlob } from '../export/download';
  import { boundsOfPoints, cellRing, CLUSTER_MAX_ZOOM, DEFAULT_GRID_M, groupBlurred, ringCenter, shouldCluster } from './geo';
  import { IMAGE_OPTIONS, resolveMissing } from './icons';
  import { DENSITY_RAMP, GOLD, INK, nestPaint, speciesMatch, speciesPaint } from './palette';
  import { basemapStyle, BLANK_STYLE } from './style';
  import type { Basemap, ExportMeta, MapEntity, MapLayerId, MapView } from './types';

  maplibregl.setWorkerUrl(workerUrl);

  type Fc = FeatureCollection<Geometry, Record<string, unknown>>;

  let {
    entities,
    sectors = null,
    basemap = 'plan',
    layers,
    selectedKeys = [],
    hoverKey = null,
    gridM = DEFAULT_GRID_M,
    pickKind = null,
    view = null,
    fit = null,
    loading = false,
    labelFor,
    onview,
    onpick,
    onhover,
    onbox,
    onbounds,
    testid,
  }: {
    entities: MapEntity[];
    sectors?: Fc | null;
    basemap?: Basemap;
    layers: ReadonlySet<MapLayerId>;
    selectedKeys?: string[];
    hoverKey?: string | null;
    gridM?: number;
    pickKind?: 'observation' | 'nest' | null;
    view?: MapView | null;
    fit?: { n: number; keys: string[] | null } | null;
    loading?: boolean;
    labelFor?: (key: string) => string;
    onview?: (view: MapView, final: boolean) => void;
    onpick?: (keys: string[], additive: boolean) => void;
    onhover?: (key: string | null) => void;
    onbox?: (keys: string[], additive: boolean) => void;
    onbounds?: (bounds: [number, number, number, number]) => void;
    testid?: string;
  } = $props();

  let wrap = $state<HTMLDivElement>();
  let host = $state<HTMLDivElement>();
  let map: maplibregl.Map | undefined;
  let installed = $state(0);
  let styleFailed = $state(false);
  let rect = $state<{ x: number; y: number; w: number; h: number } | null>(null);
  let tip = $state<{ x: number; y: number; text: string } | null>(null);
  let lastFit = -1;
  let fitted = false;

  const theme = $derived(resolvedTheme());
  const visible = $derived(
    entities.filter((e) => (e.kind === 'observation' ? layers.has('obs') : layers.has('nids'))),
  );
  const byKey = $derived(new Map(entities.map((e) => [e.key, e])));
  const obsPoints = $derived(visible.filter((e) => e.kind === 'observation' && !e.blurred));
  const nestPoints = $derived(visible.filter((e) => e.kind === 'nest' && !e.blurred));
  const cells = $derived(layers.has('mailles') ? groupBlurred(visible) : []);
  const clusterObs = $derived(shouldCluster(obsPoints.length));
  const clusterNests = $derived(shouldCluster(nestPoints.length));
  const ink = $derived(basemap === 'ortho' ? '#ffffff' : theme === 'dark' ? '#F3EEDC' : INK);
  const outline = $derived(basemap === 'ortho' ? INK : theme === 'dark' ? '#16252E' : '#ffffff');
  const clusterFill = $derived(theme === 'dark' ? '#6FCFA6' : '#14503F');
  const sizeKey = (e: MapEntity) => (e.kind === 'nest' ? 13 : 10);

  const raw = (key: string) => key.slice(2);

  function reduceMotion(): boolean {
    const m = document.documentElement.dataset.motion;
    return m === 'reduce' || (m !== 'full' && matchMedia('(prefers-reduced-motion: reduce)').matches);
  }

  function pointFc(list: MapEntity[]): Fc {
    return {
      type: 'FeatureCollection',
      features: list.map((e) => ({ type: 'Feature', properties: { key: e.key, code: e.code }, geometry: { type: 'Point', coordinates: [e.lon, e.lat] } })),
    };
  }

  function setData(id: string, data: Fc): void {
    (map?.getSource(id) as maplibregl.GeoJSONSource | undefined)?.setData(data);
  }

  function pushPoints() {
    setData('obs', pointFc(obsPoints));
    setData('nests', pointFc(nestPoints));
    setData('heat', pointFc(visible));
  }

  function pushCells() {
    const t = theme;
    setData('cells', {
      type: 'FeatureCollection',
      features: cells.map((c) => ({
        type: 'Feature',
        properties: { keys: JSON.stringify(c.keys), kind: c.kind, hatch: `hatch|${cellColor(c.kind, c.code)}`, color: cellColor(c.kind, c.code) },
        geometry: { type: 'Polygon', coordinates: [cellRing(c.lat, c.lon, gridM)] },
      })),
    });
    setData('cell-labels', {
      type: 'FeatureCollection',
      features: cells.map((c) => ({
        type: 'Feature',
        properties: { label: `cell|${c.keys.length}|${t}` },
        geometry: { type: 'Point', coordinates: [c.lon, c.lat] },
      })),
    });
  }

  function cellColor(kind: string, code: string): string {
    return kind === 'observation' ? speciesColor(code) : nestColor(code);
  }

  const speciesColor = (code: string) => speciesPaint(code, theme);
  const nestColor = (code: string) => nestPaint(code, theme).stroke;

  function pushSectors() {
    const fc: Fc = sectors ?? { type: 'FeatureCollection', features: [] };
    setData('sectors', fc);
    const labels: Feature<Geometry, Record<string, unknown>>[] = [];
    for (const f of fc.features) {
      const name = f.properties?.name;
      const g = f.geometry;
      if (typeof name !== 'string' || !g) continue;
      const ring = g.type === 'Polygon' ? g.coordinates[0] : g.type === 'MultiPolygon' ? g.coordinates[0]?.[0] : undefined;
      if (!ring) continue;
      labels.push({ type: 'Feature', properties: { label: `name|${name}|${theme}` }, geometry: { type: 'Point', coordinates: ringCenter(ring) } });
    }
    setData('sector-labels', { type: 'FeatureCollection', features: labels });
  }

  function selFeatures(keys: string[], extra: Record<string, unknown> = {}): { points: Fc; polys: Fc } {
    const points: Fc['features'] = [];
    const polys: Fc['features'] = [];
    const seen = new Set<string>();
    for (const k of keys) {
      const e = byKey.get(k);
      if (!e) continue;
      if (e.blurred) {
        const id = `${e.kind}|${e.lat.toFixed(5)},${e.lon.toFixed(5)}`;
        if (seen.has(id)) continue;
        seen.add(id);
        polys.push({ type: 'Feature', properties: extra, geometry: { type: 'Polygon', coordinates: [cellRing(e.lat, e.lon, gridM)] } });
      } else {
        points.push({ type: 'Feature', properties: { r: sizeKey(e), ...extra }, geometry: { type: 'Point', coordinates: [e.lon, e.lat] } });
      }
    }
    return { points: { type: 'FeatureCollection', features: points }, polys: { type: 'FeatureCollection', features: polys } };
  }

  function pushSelection() {
    const s = selFeatures(selectedKeys);
    setData('sel-pts', s.points);
    setData('sel-cells', s.polys);
    const h = selFeatures(hoverKey ? [hoverKey] : []);
    setData('hover-pts', h.points);
    setData('hover-cells', h.polys);
  }

  function clusterLayers(prefix: string, source: string) {
    if (!map) return;
    map.addLayer({
      id: `${prefix}-cluster`,
      type: 'circle',
      source,
      filter: ['has', 'point_count'],
      paint: {
        'circle-color': clusterFill,
        'circle-opacity': 0.92,
        'circle-radius': ['step', ['get', 'point_count'], 13, 10, 16, 100, 20, 1000, 25] as ExpressionSpecification,
        'circle-stroke-color': outline,
        'circle-stroke-width': 2,
      },
    });
    map.addLayer({
      id: `${prefix}-cluster-count`,
      type: 'symbol',
      source,
      filter: ['has', 'point_count'],
      layout: {
        'icon-image': ['concat', 'count|', ['get', 'point_count_abbreviated'], '|', theme] as ExpressionSpecification,
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
      },
    });
  }

  function install() {
    const m = map;
    if (!m) return;
    for (const id of [
      'heat', 'sectors-fill', 'sectors-line', 'sectors-name', 'cells-fill', 'cells-line', 'cells-label', 'obs-circle', 'obs-cluster', 'obs-cluster-count',
      'nests-icon', 'nests-cluster', 'nests-cluster-count', 'hover-halo', 'hover-cell', 'sel-ring', 'sel-cell',
    ]) {
      if (m.getLayer(id)) m.removeLayer(id);
    }
    for (const id of ['heat', 'sectors', 'sector-labels', 'cells', 'cell-labels', 'obs', 'nests', 'hover-pts', 'hover-cells', 'sel-pts', 'sel-cells']) {
      if (m.getSource(id)) m.removeSource(id);
    }
    const empty: Fc = { type: 'FeatureCollection', features: [] };
    const cluster = (on: boolean) => (on ? { cluster: true, clusterMaxZoom: CLUSTER_MAX_ZOOM, clusterRadius: 48 } : {});
    m.addSource('heat', { type: 'geojson', data: empty });
    m.addSource('sectors', { type: 'geojson', data: empty });
    m.addSource('sector-labels', { type: 'geojson', data: empty });
    m.addSource('cells', { type: 'geojson', data: empty });
    m.addSource('cell-labels', { type: 'geojson', data: empty });
    m.addSource('obs', { type: 'geojson', data: empty, ...cluster(clusterObs) });
    m.addSource('nests', { type: 'geojson', data: empty, ...cluster(clusterNests) });
    for (const id of ['hover-pts', 'hover-cells', 'sel-pts', 'sel-cells']) m.addSource(id, { type: 'geojson', data: empty });

    m.addLayer({
      id: 'heat',
      type: 'heatmap',
      source: 'heat',
      layout: { visibility: layers.has('densite') ? 'visible' : 'none' },
      paint: {
        'heatmap-weight': 1,
        'heatmap-intensity': ['interpolate', ['linear'], ['zoom'], 5, 0.6, 12, 1.6] as ExpressionSpecification,
        'heatmap-radius': ['interpolate', ['linear'], ['zoom'], 5, 12, 12, 34] as ExpressionSpecification,
        'heatmap-opacity': 0.85,
        'heatmap-color': [
          'interpolate',
          ['linear'],
          ['heatmap-density'],
          0,
          DENSITY_RAMP[0]!,
          0.2,
          DENSITY_RAMP[1]!,
          0.45,
          DENSITY_RAMP[2]!,
          0.7,
          DENSITY_RAMP[3]!,
          1,
          DENSITY_RAMP[4]!,
        ] as ExpressionSpecification,
      },
    });
    const secVis = layers.has('secteurs') ? 'visible' : 'none';
    m.addLayer({ id: 'sectors-fill', type: 'fill', source: 'sectors', layout: { visibility: secVis }, paint: { 'fill-color': ink, 'fill-opacity': 0.05 } });
    m.addLayer({
      id: 'sectors-line',
      type: 'line',
      source: 'sectors',
      layout: { visibility: secVis },
      paint: { 'line-color': ink, 'line-width': 1.75, 'line-dasharray': [3, 2] },
    });
    m.addLayer({
      id: 'sectors-name',
      type: 'symbol',
      source: 'sector-labels',
      layout: { visibility: secVis, 'icon-image': ['get', 'label'], 'icon-allow-overlap': true, 'icon-ignore-placement': true },
    });
    m.addLayer({
      id: 'cells-fill',
      type: 'fill',
      source: 'cells',
      paint: { 'fill-pattern': ['get', 'hatch'] as ExpressionSpecification, 'fill-opacity': 0.55 },
    });
    m.addLayer({
      id: 'cells-line',
      type: 'line',
      source: 'cells',
      paint: { 'line-color': ['get', 'color'] as ExpressionSpecification, 'line-width': 1.5, 'line-dasharray': [3, 2] },
    });
    m.addLayer({
      id: 'cells-label',
      type: 'symbol',
      source: 'cell-labels',
      layout: { 'icon-image': ['get', 'label'], 'icon-allow-overlap': true, 'icon-ignore-placement': true },
    });
    m.addLayer({
      id: 'obs-circle',
      type: 'circle',
      source: 'obs',
      filter: ['!', ['has', 'point_count']],
      paint: {
        'circle-color': speciesMatch(theme) as ExpressionSpecification,
        'circle-radius': ['interpolate', ['linear'], ['zoom'], 5, 4, 10, 6, 14, 8] as ExpressionSpecification,
        'circle-stroke-color': outline,
        'circle-stroke-width': 1.5,
      },
    });
    clusterLayers('obs', 'obs');
    m.addLayer({
      id: 'nests-icon',
      type: 'symbol',
      source: 'nests',
      filter: ['!', ['has', 'point_count']],
      layout: {
        'icon-image': ['concat', 'nest|', ['get', 'code'], '|', theme] as ExpressionSpecification,
        'icon-allow-overlap': true,
        'icon-ignore-placement': true,
        'icon-size': ['interpolate', ['linear'], ['zoom'], 5, 0.8, 11, 1, 15, 1.2] as ExpressionSpecification,
      },
    });
    clusterLayers('nests', 'nests');
    m.addLayer({
      id: 'hover-cell',
      type: 'fill',
      source: 'hover-cells',
      paint: { 'fill-color': GOLD, 'fill-opacity': 0.3 },
    });
    m.addLayer({
      id: 'hover-halo',
      type: 'circle',
      source: 'hover-pts',
      paint: {
        'circle-radius': ['+', ['get', 'r'], 5] as ExpressionSpecification,
        'circle-color': GOLD,
        'circle-opacity': 0.4,
        'circle-stroke-color': GOLD,
        'circle-stroke-width': 1.5,
      },
    });
    m.addLayer({ id: 'sel-cell', type: 'line', source: 'sel-cells', paint: { 'line-color': GOLD, 'line-width': 3.5 } });
    m.addLayer({
      id: 'sel-ring',
      type: 'circle',
      source: 'sel-pts',
      paint: {
        'circle-radius': ['+', ['get', 'r'], 2] as ExpressionSpecification,
        'circle-color': 'rgba(0,0,0,0)',
        'circle-stroke-color': GOLD,
        'circle-stroke-width': 3,
      },
    });
    installed = untrack(() => installed) + 1;
  }

  $effect(() => {
    void installed;
    void obsPoints;
    void nestPoints;
    void visible;
    if (installed) pushPoints();
  });
  $effect(() => {
    void installed;
    void cells;
    void theme;
    if (installed) pushCells();
  });
  $effect(() => {
    void installed;
    void sectors;
    void theme;
    if (installed) pushSectors();
  });
  $effect(() => {
    void installed;
    void selectedKeys;
    void hoverKey;
    void byKey;
    if (installed) pushSelection();
  });
  $effect(() => {
    void clusterObs;
    void clusterNests;
    void theme;
    void ink;
    void outline;
    if (map && untrack(() => installed) > 0) install();
  });
  $effect(() => {
    const vis = (on: boolean) => (on ? 'visible' : 'none');
    void installed;
    if (!map || !installed) return;
    for (const id of ['sectors-fill', 'sectors-line', 'sectors-name']) map.setLayoutProperty(id, 'visibility', vis(layers.has('secteurs')));
    map.setLayoutProperty('heat', 'visibility', vis(layers.has('densite')));
  });

  let appliedBasemap: Basemap | null = null;
  $effect(() => {
    const next = basemap;
    if (!map || appliedBasemap === null || appliedBasemap === next) return;
    appliedBasemap = next;
    installed = 0;
    map.setStyle(basemapStyle(next), { diff: false });
  });

  function entityAt(point: maplibregl.PointLike): { keys: string[]; cluster: maplibregl.MapGeoJSONFeature | null } {
    if (!map) return { keys: [], cluster: null };
    const [x, y] = Array.isArray(point) ? point : [point.x, point.y];
    const box: [maplibregl.PointLike, maplibregl.PointLike] = [
      [x - 6, y - 6],
      [x + 6, y + 6],
    ];
    const existing = ['nests-icon', 'obs-circle', 'obs-cluster', 'nests-cluster', 'cells-fill'].filter((id) => map!.getLayer(id));
    const found = map.queryRenderedFeatures(box, { layers: existing });
    let best: { d: number; keys: string[]; cluster: maplibregl.MapGeoJSONFeature | null } | null = null;
    for (const f of found) {
      let d = 36;
      if (f.geometry.type === 'Point') {
        const p = map.project(f.geometry.coordinates as [number, number]);
        d = Math.hypot(p.x - x, p.y - y);
      }
      if (best && d >= best.d) continue;
      if (f.properties?.cluster) best = { d, keys: [], cluster: f };
      else if (f.layer.id === 'cells-fill') best = { d, keys: JSON.parse(String(f.properties?.keys ?? '[]')) as string[], cluster: null };
      else if (f.properties?.key) best = { d, keys: [String(f.properties.key)], cluster: null };
    }
    if (best) return { keys: best.keys, cluster: best.cluster };
    return { keys: [], cluster: null };
  }

  function bind(m: maplibregl.Map) {
    m.on('mousemove', (e) => {
      if (boxing) return;
      const { keys, cluster } = entityAt(e.point);
      m.getCanvas().style.cursor = keys.length || cluster ? 'pointer' : '';
      const key = keys[0] ?? null;
      if (key !== (hoverKey ?? null)) onhover?.(key);
      if (key && labelFor) tip = { x: e.point.x, y: e.point.y, text: keys.length > 1 ? `${keys.length} éléments (position floutée)` : labelFor(key) };
      else tip = null;
    });
    m.getCanvas().addEventListener('mouseleave', () => {
      tip = null;
      onhover?.(null);
    });
    m.on('click', async (e) => {
      if (boxing || suppressClick) return;
      const { keys, cluster } = entityAt(e.point);
      if (cluster) {
        const src = m.getSource(cluster.source) as maplibregl.GeoJSONSource;
        const zoom = await src.getClusterExpansionZoom(Number(cluster.properties.cluster_id));
        m.easeTo({ center: (cluster.geometry as GeoJSON.Point).coordinates as [number, number], zoom, duration: reduceMotion() ? 0 : 350 });
        return;
      }
      onpick?.(keys, e.originalEvent.ctrlKey || e.originalEvent.metaKey);
    });
    m.on('moveend', () => {
      const c = m.getCenter();
      onview?.({ lng: c.lng, lat: c.lat, zoom: m.getZoom() }, true);
      const b = m.getBounds();
      onbounds?.([b.getWest(), b.getSouth(), b.getEast(), b.getNorth()]);
    });
    m.setMissingStyleImageResolver((id) => {
      if (m.hasImage(id)) return;
      const img = resolveMissing(id);
      if (img) m.addImage(id, img, IMAGE_OPTIONS);
    });
    m.on('style.load', () => install());
    m.on('error', (e) => {
      if (!styleFailed && !m.isStyleLoaded()) {
        styleFailed = true;
        console.warn('Fond de carte indisponible', e.error);
        m.setStyle(BLANK_STYLE, { diff: false });
      }
    });
  }

  let boxing = false;
  let suppressClick = false;

  function onMouseDownCapture(e: MouseEvent) {
    if (!e.shiftKey || e.button !== 0 || !map || !wrap) return;
    e.preventDefault();
    e.stopPropagation();
    const base = wrap.getBoundingClientRect();
    const x0 = e.clientX - base.left;
    const y0 = e.clientY - base.top;
    boxing = true;
    tip = null;
    const move = (ev: MouseEvent) => {
      const x = ev.clientX - base.left;
      const y = ev.clientY - base.top;
      rect = { x: Math.min(x, x0), y: Math.min(y, y0), w: Math.abs(x - x0), h: Math.abs(y - y0) };
    };
    const up = (ev: MouseEvent) => {
      window.removeEventListener('mousemove', move, true);
      window.removeEventListener('mouseup', up, true);
      const r = rect;
      rect = null;
      boxing = false;
      suppressClick = true;
      setTimeout(() => (suppressClick = false), 0);
      if (!r || (r.w < 3 && r.h < 3) || !map) return;
      const keys: string[] = [];
      for (const ent of entities) {
        if (pickKind && ent.kind !== pickKind) continue;
        if (!(ent.kind === 'observation' ? layers.has('obs') : layers.has('nids'))) continue;
        if (ent.blurred && !layers.has('mailles')) continue;
        const p = map.project([ent.lon, ent.lat]);
        if (p.x >= r.x && p.x <= r.x + r.w && p.y >= r.y && p.y <= r.y + r.h) keys.push(ent.key);
      }
      onbox?.(keys, ev.ctrlKey || ev.metaKey);
    };
    window.addEventListener('mousemove', move, true);
    window.addEventListener('mouseup', up, true);
  }

  export function zoomIn() {
    map?.zoomIn({ duration: reduceMotion() ? 0 : 250 });
  }
  export function zoomOut() {
    map?.zoomOut({ duration: reduceMotion() ? 0 : 250 });
  }

  export function fitTo(keys: string[] | null) {
    if (!map) return;
    const list = keys && keys.length ? keys.map((k) => byKey.get(k)).filter((e): e is MapEntity => !!e) : visible;
    const b = boundsOfPoints(list);
    if (!b) return;
    const duration = reduceMotion() ? 0 : 450;
    if (b[0] === b[2] && b[1] === b[3]) map.easeTo({ center: [b[0], b[1]], zoom: Math.max(map.getZoom(), 13), duration });
    else map.fitBounds([[b[0], b[1]], [b[2], b[3]]], { padding: 64, maxZoom: 13, duration });
  }

  $effect(() => {
    const request = fit;
    if (!request || !installed || request.n === lastFit) return;
    lastFit = request.n;
    fitTo(request.keys);
  });

  $effect(() => {
    if (fitted || !installed || view || visible.length === 0) return;
    fitted = true;
    if (!fit) fitTo(null);
  });

  export async function exportPng(meta: ExportMeta, filename: string) {
    if (!map) return;
    map.triggerRepaint();
    await new Promise<void>((resolve) => map!.once('render', () => resolve()));
    const src = map.getCanvas();
    const k = src.width / (wrap?.clientWidth || src.width);
    const head = Math.round(58 * k);
    const out = document.createElement('canvas');
    out.width = src.width;
    out.height = src.height + head;
    const ctx = out.getContext('2d')!;
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, out.width, out.height);
    ctx.drawImage(src, 0, head);
    ctx.fillStyle = INK;
    ctx.textBaseline = 'top';
    ctx.font = `600 ${16 * k}px "IBM Plex Sans Variable", system-ui, sans-serif`;
    ctx.fillText(meta.title, 12 * k, 8 * k);
    ctx.font = `${12 * k}px "IBM Plex Sans Variable", system-ui, sans-serif`;
    ctx.fillStyle = '#4C6472';
    ctx.fillText(meta.filters || 'Aucun filtre', 12 * k, 30 * k);
    ctx.fillText(`${meta.count} · ${meta.date}`, 12 * k, 44 * k);
    downloadBlob(await canvasToBlob(out), filename);
  }

  onMount(() => {
    if (!host || !wrap) return;
    const m = new maplibregl.Map({
      container: host,
      style: basemapStyle(basemap),
      center: view ? [view.lng, view.lat] : [6.0, 48.6],
      zoom: view?.zoom ?? 7.6,
      boxZoom: false,
      canvasContextAttributes: { preserveDrawingBuffer: true },
      attributionControl: { compact: false },
      dragRotate: false,
      pitchWithRotate: false,
      maxZoom: 18,
    });
    m.touchZoomRotate.disableRotation();
    m.addControl(new maplibregl.ScaleControl({ unit: 'metric', maxWidth: 110 }), 'bottom-left');
    map = m;
    appliedBasemap = basemap;
    bind(m);
    wrap.addEventListener('mousedown', onMouseDownCapture, true);
    const ro = new ResizeObserver(() => m.resize());
    ro.observe(wrap);

    if (config.qa) {
      const w = window as unknown as { __sbQa?: Record<string, unknown> };
      w.__sbQa = {
        ...w.__sbQa,
        map: {
          settled: () => !m.isMoving() && m.loaded(),
          project(id: string) {
            const e = byKey.get(id) ?? entities.find((x) => x.id === id);
            if (!e || !wrap) return null;
            const p = m.project([e.lon, e.lat]);
            const box = host!.getBoundingClientRect();
            return { x: Math.round(box.left + p.x), y: Math.round(box.top + p.y), visible: p.x >= 0 && p.y >= 0 && p.x <= box.width && p.y <= box.height };
          },
        },
      };
    }

    return () => {
      ro.disconnect();
      wrap?.removeEventListener('mousedown', onMouseDownCapture, true);
      m.remove();
      map = undefined;
    };
  });
</script>

<div
  class="map"
  bind:this={wrap}
  role="region"
  aria-label="Carte"
  data-testid={testid}
  data-feature-count={visible.length}
  data-selected-ids={selectedKeys.map(raw).join(',')}
  data-hover-id={hoverKey ? raw(hoverKey) : ''}
  data-blurred-count={cells.length}
  data-basemap={basemap}
  data-ready={installed > 0}
  data-loading={loading}
>
  <div class="host" bind:this={host}></div>
  {#if rect}<div class="box" style:left="{rect.x}px" style:top="{rect.y}px" style:width="{rect.w}px" style:height="{rect.h}px"></div>{/if}
  {#if tip}<div class="tip" style:left="{tip.x + 14}px" style:top="{tip.y + 14}px" role="status">{tip.text}</div>{/if}
  {#if loading}
    <div class="dim" role="status"><span>Chargement des données…</span></div>
  {/if}
  {#if styleFailed}<p class="fail">Fond de carte indisponible : seules les données sont affichées.</p>{/if}
</div>

<style>
  .map {
    position: relative;
    width: 100%;
    height: 100%;
    min-height: 0;
    overflow: hidden;
    background: var(--surface-muted);
  }
  .host {
    position: absolute;
    inset: 0;
  }
  .host :global(.maplibregl-canvas:focus-visible) {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .host :global(.maplibregl-ctrl-attrib) {
    font: var(--text-xs);
    color: var(--text);
  }
  .host :global(.maplibregl-ctrl-scale) {
    font: var(--text-xs);
  }
  .box {
    position: absolute;
    z-index: 5;
    border: 1.5px solid var(--primary);
    background: color-mix(in srgb, var(--primary) 14%, transparent);
    pointer-events: none;
  }
  .tip {
    position: absolute;
    z-index: 6;
    max-width: 260px;
    padding: var(--space-1) var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
    color: var(--text);
    font: var(--text-sm);
    pointer-events: none;
    white-space: nowrap;
  }
  .dim {
    position: absolute;
    inset: 0;
    z-index: 4;
    display: grid;
    place-items: center;
    background: color-mix(in srgb, var(--canvas) 55%, transparent);
    color: var(--text-muted);
    font: var(--text-md);
  }
  .fail {
    position: absolute;
    left: var(--space-3);
    bottom: 28px;
    margin: 0;
    padding: var(--space-1) var(--space-2);
    border-radius: var(--radius-control);
    background: var(--warning-surface);
    color: var(--warning-text);
    font: var(--text-sm);
  }
</style>
