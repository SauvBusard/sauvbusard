<script lang="ts">
  import * as maplibregl from 'maplibre-gl';
  import type { Feature, FeatureCollection } from 'geojson';
  import workerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import { onMount } from 'svelte';
  import { config } from '../../../app/config';
  import { canvasToBlob, downloadBlob } from '../../../lib/export/download';
  import { filters } from '../../../lib/opendata/filters.svelte';
  import { cellPolygon, densitySql, nestPointsSql } from '../../../lib/opendata/queries';
  import { queryObjects } from '../../../lib/opendata/duckdb';
  import { snapshot } from '../../../lib/opendata/snapshot.svelte';
  import { speciesColor, SPECIES_COLORS } from '../../../lib/opendata/species';
  import { TID } from '../testids';

  maplibregl.setWorkerUrl(workerUrl);

  let container: HTMLDivElement | undefined = $state();
  let map: maplibregl.Map | undefined;
  let ready = $state(false);
  let styleFailed = $state(false);
  let requestId = 0;

  const EMPTY: FeatureCollection = { type: 'FeatureCollection', features: [] };

  const BASE_STYLE: maplibregl.StyleSpecification = {
    version: 8,
    sources: {},
    layers: [{ id: 'bg', type: 'background', paint: { 'background-color': '#e9e6dc' } }],
  };

  function addLayers(m: maplibregl.Map) {
    if (m.getSource('departements')) return;
    m.addSource('departements', { type: 'geojson', data: snapshot.departementsGeo ?? EMPTY });
    m.addSource('density', { type: 'geojson', data: EMPTY });
    m.addSource('nests', { type: 'geojson', data: EMPTY });
    m.addLayer({
      id: 'density-fill',
      type: 'fill',
      source: 'density',
      paint: {
        'fill-color': ['interpolate', ['linear'], ['to-number', ['get', 'n']], 1, '#fde68a', 5, '#f59e0b', 15, '#c2410c', 40, '#7f1d1d'],
        'fill-opacity': 0.6,
      },
    });
    m.addLayer({
      id: 'departements-line',
      type: 'line',
      source: 'departements',
      paint: { 'line-color': '#3b3226', 'line-width': 1.5, 'line-dasharray': [3, 2] },
    });
    m.addLayer({
      id: 'nests-circle',
      type: 'circle',
      source: 'nests',
      paint: {
        'circle-radius': 6,
        'circle-color': ['get', 'color'],
        'circle-stroke-color': '#ffffff',
        'circle-stroke-width': 2,
      },
    });
  }

  onMount(() => {
    if (!container) return;
    const m = new maplibregl.Map({
      container,
      style: config.mapStyleUrl,
      center: [5.9, 48.7],
      zoom: 6.5,
      canvasContextAttributes: { preserveDrawingBuffer: true },
      attributionControl: { compact: true },
    });
    m.addControl(new maplibregl.NavigationControl({ showCompass: false }), 'top-right');
    map = m;
    const onReady = () => {
      addLayers(m);
      ready = true;
    };
    m.on('load', onReady);
    m.on('error', (e) => {
      if (!m.isStyleLoaded() && !ready && !styleFailed) {
        styleFailed = true;
        console.warn('Style de carte indisponible', e.error);
        m.setStyle(BASE_STYLE);
        m.once('styledata', onReady);
      }
    });
    return () => m.remove();
  });

  function setData(id: string, data: FeatureCollection) {
    (map?.getSource(id) as maplibregl.GeoJSONSource | undefined)?.setData(data);
  }

  function boundsOf(fc: FeatureCollection): maplibregl.LngLatBounds | null {
    const b = new maplibregl.LngLatBounds();
    let any = false;
    const visit = (c: unknown): void => {
      if (Array.isArray(c) && typeof c[0] === 'number') {
        b.extend(c as [number, number]);
        any = true;
      } else if (Array.isArray(c)) c.forEach(visit);
    };
    for (const f of fc.features) visit((f.geometry as { coordinates?: unknown }).coordinates);
    return any ? b : null;
  }

  $effect(() => {
    const f = { ...filters };
    if (!ready || !map) return;
    const id = ++requestId;
    void (async () => {
      const [cells, nests] = await Promise.all([
        queryObjects<{ gx: number; gy: number; n: number }>(densitySql(f)),
        queryObjects<{ nest_id: string; species: string; status: string; lat: number; lon: number }>(nestPointsSql(f)),
      ]);
      if (id !== requestId) return;
      const density: FeatureCollection = {
        type: 'FeatureCollection',
        features: cells.map((c) => ({
          type: 'Feature',
          properties: { n: c.n },
          geometry: { type: 'Polygon', coordinates: [cellPolygon(c.gx, c.gy)] },
        })),
      };
      const points: FeatureCollection = {
        type: 'FeatureCollection',
        features: nests.map((n) => ({
          type: 'Feature',
          properties: { species: n.species, status: n.status, color: speciesColor(n.species) },
          geometry: { type: 'Point', coordinates: [n.lon, n.lat] },
        })),
      };
      setData('density', density);
      setData('nests', points);
      const target = f.departement
        ? { type: 'FeatureCollection' as const, features: (snapshot.departementsGeo?.features ?? []).filter((x: Feature) => x.properties?.code === f.departement) }
        : f.region
          ? { type: 'FeatureCollection' as const, features: (snapshot.departementsGeo?.features ?? []).filter((x: Feature) => x.properties?.region_code === f.region) }
          : { type: 'FeatureCollection' as const, features: [...density.features, ...points.features] };
      const bounds = boundsOf(target) ?? boundsOf(snapshot.departementsGeo ?? EMPTY);
      if (bounds && map) map.fitBounds(bounds, { padding: 40, maxZoom: 11, duration: 400 });
    })();
  });

  async function exportPng() {
    if (!map) return;
    map.triggerRepaint();
    await new Promise<void>((resolve) => map!.once('render', () => resolve()));
    downloadBlob(await canvasToBlob(map.getCanvas()), 'sauvbusard-carte.png');
  }
</script>

<section class="card" aria-label="Carte">
  <div class="head">
    <h2>Carte des observations et des nids</h2>
    <button type="button" data-testid={TID.dash.mapExportPng} disabled={!ready} onclick={exportPng}>Exporter PNG</button>
  </div>
  <div class="map" bind:this={container} data-testid={TID.dash.map} data-ready={ready}></div>
  <ul class="legend" aria-label="Légende">
    <li><span class="ramp"></span> Observations par maille de 0,05° (couleur)</li>
    <li>Nids (cercles) :</li>
    {#each Object.entries(SPECIES_COLORS) as [code, color] (code)}
      {#if code !== 'maillardi'}
        <li><span class="dot" style:background={color}></span>{snapshot.catalog?.species.find((s) => s.value === code)?.label ?? code}</li>
      {/if}
    {/each}
  </ul>
  {#if styleFailed}<p class="muted">Fond de carte indisponible : seules les données sont affichées.</p>{/if}
</section>

<style>
  .head {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 1rem;
  }
  .map {
    height: 460px;
    border-radius: 8px;
    overflow: hidden;
  }
  .legend {
    list-style: none;
    display: flex;
    flex-wrap: wrap;
    gap: 0.25rem 1rem;
    padding: 0;
    margin: 0.5rem 0 0;
    font-size: 0.85rem;
  }
  .dot {
    display: inline-block;
    width: 0.8rem;
    height: 0.8rem;
    border-radius: 50%;
    margin-right: 0.3rem;
    vertical-align: middle;
  }
  .ramp {
    display: inline-block;
    width: 3rem;
    height: 0.7rem;
    vertical-align: middle;
    background: linear-gradient(90deg, #fde68a, #f59e0b, #c2410c, #7f1d1d);
    margin-right: 0.3rem;
  }
</style>
