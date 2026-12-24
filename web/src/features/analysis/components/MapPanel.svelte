<script lang="ts">
  import { mount, unmount } from 'svelte';
  import type { Feature } from 'geojson';
  import ChartCard from '../../../lib/ui/ChartCard.svelte';
  import RadioGroup from '../../../lib/ui/RadioGroup.svelte';
  import Skeleton from '../../../lib/ui/Skeleton.svelte';
  import { toCsv, type Cell } from '../../../lib/export/csv';
  import { downloadText } from '../../../lib/export/download';
  import { exportFileName, scopeOf } from '../../../lib/export/filename';
  import { exportNotice } from '../../../lib/opendata/notice';
  import { composePng, type PngLegend, type PngLegendItem } from '../../../lib/opendata/exportPng';
  import { liveQuery } from '../../../lib/opendata/liveQuery.svelte';
  import { classOf, countThresholds, emptyBounds, extend, extendGeometry, fit, MAP_H, MAP_W, pathOf, RATE_THRESHOLDS } from '../../../lib/opendata/mapModel';
  import { LIGHT, palette, speciesFill, type Palette } from '../../../lib/opendata/plot.svelte';
  import { densitySql, GRID_DEG, nestPointsSql, rateBySql, sampleSql } from '../../../lib/opendata/queries';
  import { currentFilters, scope, setCross } from '../../../lib/opendata/scope.svelte';
  import { subtitleOf } from '../../../lib/opendata/scopeLabel';
  import { catalogDepartements, departementLabel, snapshot } from '../../../lib/opendata/snapshot.svelte';
  import { LOW_NESTS, MIN_N } from '../../../lib/opendata/stats';
  import { formatDate, formatInt, formatNumber } from '../../../lib/ui/format';
  import MapSvg, { type MapCell, type MapDot, type MapShape } from './MapSvg.svelte';
  import StatTable from './StatTable.svelte';

  type Mode = 'mailles' | 'departements' | 'sectors';

  let mode = $state<Mode>('departements');
  let view = $state<'chart' | 'table'>('chart');

  const filters = $derived(currentFilters());
  const p = $derived(palette());

  const cells = liveQuery<{ gx: number; gy: number; n: number }>(() => densitySql(filters));
  const nests = liveQuery<{ species: string; status: string; lat: number; lon: number }>(() => nestPointsSql(filters));
  const deps = liveQuery<{ key: string; nests: number; successes: number; failures: number; finished: number; fledged: number }>(() =>
    rateBySql('departement_code', filters, { ignore: ['departement'] }),
  );
  const sectors = liveQuery<{ key: string; nests: number; successes: number; failures: number; finished: number; fledged: number }>(() =>
    rateBySql('sector_id', filters),
  );
  const sample = liveQuery<{ nests: number; observations: number }>(() => sampleSql(filters));

  const loading = $derived(cells.loading || deps.loading || sectors.loading);

  interface Zone {
    code: string;
    name: string;
    nests: number;
    finished: number;
    successes: number;
    rate: number | null;
  }

  function zonesOf(rows: typeof deps.rows, name: (code: string) => string): Zone[] {
    return rows.map((r) => ({ code: r.key, name: name(r.key), nests: r.nests, finished: r.finished, successes: r.successes, rate: r.finished ? r.successes / r.finished : null }));
  }

  const depZones = $derived(zonesOf(deps.rows, (c) => departementLabel(c)));
  const sectorZones = $derived(zonesOf(sectors.rows, (c) => snapshot.catalog?.sectors.find((s) => s.value === c)?.label ?? c));

  function zoneTitle(z: Zone | undefined, name: string): string {
    if (!z) return `${name} : aucune donnée`;
    if (z.nests < LOW_NESTS) return `${name} : effectif faible (${formatInt(z.nests)} nid${z.nests > 1 ? 's' : ''})`;
    if (z.rate === null || z.finished < MIN_N) return `${name} : n trop faible (${formatInt(z.finished)} nid${z.finished > 1 ? 's' : ''} terminé${z.finished > 1 ? 's' : ''} sur ${formatInt(z.nests)})`;
    return `${name} : ${formatNumber(z.rate * 100, 0)} % de succès sur ${formatInt(z.finished)} nids terminés`;
  }

  function rateFill(z: Zone | undefined, pal: Palette): { fill: string | null; hatched: boolean } {
    if (!z) return { fill: null, hatched: false };
    if (z.nests < LOW_NESTS) return { fill: null, hatched: true };
    if (z.rate === null || z.finished < MIN_N) return { fill: pal.dark ? '#33495A' : '#D8D2BC', hatched: false };
    return { fill: pal.seq[classOf(z.rate, RATE_THRESHOLDS)]!, hatched: false };
  }

  const cellThresholds = $derived(countThresholds(cells.rows.map((c) => c.n)));

  function model(pal: Palette) {
    const features = (snapshot.departementsGeo?.features ?? []) as Feature[];
    const focusCodes = new Set<string>();
    if (scope.cross.departement) focusCodes.add(scope.cross.departement);
    else if (scope.departement) focusCodes.add(scope.departement);
    else if (scope.region) for (const d of catalogDepartements(scope.outside)) if (d.region === scope.region) focusCodes.add(d.value);
    else for (const d of catalogDepartements(scope.outside)) focusCodes.add(d.value);
    if (focusCodes.size === 0) for (const z of depZones) focusCodes.add(z.code);

    const b = emptyBounds();
    for (const f of features) if (focusCodes.has(String(f.properties?.code))) extendGeometry(b, f.geometry);
    if (mode === 'sectors') for (const f of snapshot.sectorsGeo?.features ?? []) extendGeometry(b, f.geometry);
    if (mode === 'mailles') for (const c of cells.rows) extend(b, c.gx * GRID_DEG, c.gy * GRID_DEG), extend(b, (c.gx + 1) * GRID_DEG, (c.gy + 1) * GRID_DEG);
    const proj = fit(b);
    if (!proj) return null;
    const { project } = proj;
    const depByCode = new Map(depZones.map((z) => [z.code, z]));

    const outlines: MapShape[] = [];
    const shapes: MapShape[] = [];
    for (const f of features) {
      const code = String(f.properties?.code ?? '');
      const { d, cx, cy } = pathOf(f.geometry, project);
      const name = departementLabel(code);
      const focus = focusCodes.has(code);
      if (mode === 'departements') {
        const z = depByCode.get(code);
        const { fill, hatched } = rateFill(z, pal);
        shapes.push({ code, d, cx, cy, fill, hatched, focus, interactive: !!z, label: focus ? code : '', title: zoneTitle(z, name) });
      } else {
        outlines.push({ code, d, cx, cy, fill: null, hatched: false, focus, interactive: false, label: '', title: name });
      }
    }
    if (mode === 'sectors') {
      const byId = new Map(sectorZones.map((z) => [z.code, z]));
      for (const f of snapshot.sectorsGeo?.features ?? []) {
        const code = String(f.properties?.id ?? '');
        const z = byId.get(code);
        const { d, cx, cy } = pathOf(f.geometry, project);
        const name = String(f.properties?.name ?? code);
        const { fill, hatched } = rateFill(z ?? { code, name, nests: 0, finished: 0, successes: 0, rate: null }, pal);
        shapes.push({ code, d, cx, cy, fill, hatched, focus: true, interactive: false, label: name, title: zoneTitle(z, name) });
      }
    }
    const cellShapes: MapCell[] = [];
    if (mode === 'mailles') {
      for (const c of cells.rows) {
        const [x, y] = project(c.gx * GRID_DEG, (c.gy + 1) * GRID_DEG);
        const [x2, y2] = project((c.gx + 1) * GRID_DEG, c.gy * GRID_DEG);
        cellShapes.push({ x, y, w: x2 - x, h: y2 - y, fill: pal.seq[classOf(c.n, cellThresholds)]!, title: `${formatInt(c.n)} observation${c.n > 1 ? 's' : ''} dans cette maille` });
      }
    }
    const dots: MapDot[] =
      mode === 'mailles'
        ? nests.rows.map((n) => {
            const [x, y] = project(n.lon, n.lat);
            return { x, y, fill: speciesFill(pal, n.species) };
          })
        : [];
    return { shapes, outlines, cells: cellShapes, dots };
  }

  const built = $derived(model(p));

  const thresholds = $derived(mode === 'mailles' ? cellThresholds : RATE_THRESHOLDS);
  const legend = $derived.by(() => {
    const t = thresholds;
    return p.seq.map((color, i) => {
      if (mode === 'mailles') {
        const lo = i === 0 ? 1 : t[i - 1]! + 1;
        const hi = i === 4 ? null : t[i]!;
        return { color, text: hi === null ? `${formatInt(lo)} et plus` : lo === hi ? formatInt(lo) : `${formatInt(lo)} à ${formatInt(hi)}` };
      }
      const lo = i === 0 ? 0 : t[i - 1]! * 100;
      const hi = i === 4 ? 100 : t[i]! * 100;
      return { color, text: `${lo} à ${hi} %` };
    });
  });

  const speciesInMap = $derived([...new Set(nests.rows.map((n) => n.species))].sort());

  const tableColumns = $derived(
    mode === 'mailles' ? ['Maille (longitude, latitude)', 'Observations'] : [mode === 'sectors' ? 'Secteur' : 'Département', 'Nids', 'Nids terminés', 'Succès', 'Taux de succès', 'Remarque'],
  );
  const tableRows = $derived.by<Cell[][]>(() => {
    if (mode === 'mailles') return [...cells.rows].sort((a, b) => b.n - a.n).map((c) => [`${(c.gx * GRID_DEG + GRID_DEG / 2).toFixed(3)}, ${(c.gy * GRID_DEG + GRID_DEG / 2).toFixed(3)}`, c.n]);
    const zones = mode === 'sectors' ? sectorZones : depZones;
    return zones.map((z) => [z.name, z.nests, z.finished, z.successes, z.rate === null ? null : Math.round(z.rate * 1000) / 1000, z.nests < LOW_NESTS ? 'effectif faible' : z.finished < 5 ? 'n trop faible' : '']);
  });

  const featureCount = $derived(mode === 'mailles' ? cells.rows.length : mode === 'sectors' ? sectorZones.length : depZones.length);
  const title = $derived(mode === 'mailles' ? 'Densité des observations par maille' : mode === 'sectors' ? 'Succès des nids par secteur' : 'Succès des nids par département');
  const subtitle = $derived(
    subtitleOf(filters, snapshot.catalog, [{ label: mode === 'mailles' ? 'observations' : 'nids', value: mode === 'mailles' ? (sample.rows[0]?.observations ?? 0) : (sample.rows[0]?.nests ?? 0) }], snapshot.manifest?.generated_at ?? null, { year: true }),
  );
  const description = $derived(tableRows.map((r) => r.join(', ')).join(' ; '));

  function pick(code: string) {
    setCross('departement', scope.cross.departement === code ? null : code);
  }

  function pngLegend(): PngLegend {
    const pal = LIGHT;
    const items: PngLegendItem[] = legend.map((l, i) => ({ text: l.text, color: pal.seq[i]!, kind: 'box' }));
    if (mode !== 'mailles') {
      items.push({ text: `Moins de ${MIN_N} nids terminés`, color: '#D8D2BC', kind: 'box' });
      items.push({ text: `Effectif faible (moins de ${LOW_NESTS} nids)`, color: pal.weak, kind: 'hatch' });
    } else {
      for (const code of speciesInMap) items.push({ text: snapshot.catalog?.species.find((s) => s.value === code)?.label ?? code, color: speciesFill(pal, code), kind: 'dot' });
    }
    return { title: mode === 'mailles' ? 'Observations par maille de 5 km' : 'Taux de succès (nids réussis / nids terminés)', items };
  }

  async function exportPng() {
    if (!built) return;
    exportNotice();
    const host = document.createElement('div');
    const instance = mount(MapSvg, {
      target: host,
      props: { shapes: built.shapes, outlines: built.outlines, cells: built.cells, dots: built.dots, p: LIGHT, width: MAP_W, height: MAP_H, title, description },
    });
    const svg = host.querySelector('svg')!;
    svg.setAttribute('width', String(MAP_W * 2));
    svg.setAttribute('height', String(MAP_H * 2));
    const xml = new XMLSerializer().serializeToString(svg);
    unmount(instance);
    const image = new Image();
    await new Promise<void>((resolve, reject) => {
      image.onload = () => resolve();
      image.onerror = () => reject(new Error('Impossible de rendre la carte en image.'));
      image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(xml)}`;
    });
    const blob = await composePng(image, MAP_W * 2, MAP_H * 2, title, subtitle, formatDate(snapshot.manifest?.generated_at ?? null), pngLegend());
    const { downloadBlob } = await import('../../../lib/export/download');
    downloadBlob(blob, exportFileName(`carte ${mode}`, scopeOf(subtitle), 'png'));
  }
</script>

<ChartCard {title} {subtitle} bind:view empty={!loading && featureCount === 0} busy={loading || !built} onexportpng={exportPng} onexportcsv={() => {
    exportNotice();
    downloadText(toCsv(tableColumns, tableRows), exportFileName(`carte ${mode}`, scopeOf(subtitle), 'csv'));
  }} testid="analysis.map.card">
  {#snippet chart()}
    <div class="map" data-testid="analysis.map" data-feature-count={featureCount} data-selected-ids={scope.cross.departement ?? ''} data-hover-id="" data-blurred-count={mode === 'mailles' ? cells.rows.length : 0} data-basemap="none">
      <div class="modes">
        <RadioGroup
          label="Mode de la carte"
          hideLabel
          size="sm"
          bind:value={mode}
          options={[
            { value: 'mailles', label: 'Mailles' },
            { value: 'departements', label: 'Départements' },
            { value: 'sectors', label: 'Secteurs' },
          ]}
          testid="analysis.map.mode"
        />
      </div>
      {#if built}
        <MapSvg shapes={built.shapes} outlines={built.outlines} cells={built.cells} dots={built.dots} {p} width={MAP_W} height={MAP_H} selected={scope.cross.departement || null} onpick={pick} {title} {description} />
      {:else}
        <Skeleton variant="block" height="320px" />
      {/if}
      <div class="legend" aria-label="Légende">
        <span class="key">{mode === 'mailles' ? 'Observations par maille de 5 km' : 'Taux de succès (nids réussis / nids terminés)'}</span>
        <span class="ramp">
          {#each legend as l (l.color)}
            <span class="step"><i style:background={l.color}></i>{l.text}</span>
          {/each}
        </span>
        {#if mode !== 'mailles'}
          <span class="step"><i style:background={p.dark ? '#33495A' : '#D8D2BC'}></i>Moins de {MIN_N} nids terminés</span>
          <span class="step"><i class="hatch" style:--hatch={p.weak}></i>Effectif faible (moins de {LOW_NESTS} nids)</span>
        {:else}
          {#each speciesInMap as code (code)}
            <span class="step"><i class="dot" style:background={speciesFill(p, code)}></i>{snapshot.catalog?.species.find((s) => s.value === code)?.label ?? code}</span>
          {/each}
        {/if}
      </div>
    </div>
  {/snippet}
  {#snippet table()}
    <StatTable columns={tableColumns} rows={tableRows} testid="analysis.map.table" caption={title} maxHeight="380px" />
  {/snippet}
</ChartCard>

<style>
  .map {
    display: grid;
    gap: var(--space-2);
    min-width: 0;
  }
  .modes {
    display: flex;
  }
  .legend {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-1) var(--space-3);
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .key {
    color: var(--text);
    font-weight: 500;
  }
  .ramp {
    display: inline-flex;
    gap: var(--space-2);
  }
  .step {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    white-space: nowrap;
  }
  .step i {
    width: 14px;
    height: 10px;
    border: 1px solid color-mix(in srgb, var(--text) 25%, transparent);
  }
  .step i.dot {
    width: 10px;
    border-radius: 50%;
  }
  .step i.hatch {
    background: repeating-linear-gradient(45deg, var(--hatch) 0 1.5px, transparent 1.5px 4px);
  }
</style>
