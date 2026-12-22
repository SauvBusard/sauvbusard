import type { FeatureCollection } from 'geojson';
import { loadTables, queryObjects } from './duckdb';
import { config } from '../../app/config';
import type { SnapshotManifest } from './schema';

export interface Option {
  value: string;
  label: string;
}

export interface Catalog {
  years: number[];
  species: Option[];
  regions: Option[];
  departements: (Option & { region: string })[];
  sectors: Option[];
  codes: Record<string, Record<string, string>>;
}

export const snapshot = $state({
  status: 'idle' as 'idle' | 'loading' | 'ready' | 'error',
  error: '',
  manifest: null as SnapshotManifest | null,
  baseUrl: '',
  catalog: null as Catalog | null,
  departementsGeo: null as FeatureCollection | null,
  sectorsGeo: null as FeatureCollection | null,
});

let started: Promise<void> | null = null;

async function load(fresh = false): Promise<void> {
  snapshot.status = 'loading';
  const baseUrl = config.snapshotUrl();
  snapshot.baseUrl = baseUrl;
  const init: RequestInit = fresh ? { cache: 'reload' } : {};
  try {
    const [manifestRes, geoRes, sectorsRes] = await Promise.all([
      fetch(new URL('manifest.json', baseUrl), init),
      fetch(new URL('departements.geojson', baseUrl), init),
      fetch(new URL('sectors.geojson', baseUrl), init),
    ]);
    if (!manifestRes.ok) throw new Error(`manifest.json : HTTP ${manifestRes.status}`);
    snapshot.manifest = (await manifestRes.json()) as SnapshotManifest;
    if (geoRes.ok) snapshot.departementsGeo = (await geoRes.json()) as FeatureCollection;
    snapshot.sectorsGeo = sectorsRes.ok ? ((await sectorsRes.json()) as FeatureCollection) : null;
    await loadTables(baseUrl, fresh);
    snapshot.catalog = await loadCatalog();
    snapshot.status = 'ready';
  } catch (e) {
    snapshot.error = e instanceof Error ? e.message : String(e);
    snapshot.status = 'error';
  }
}

export function ensureSnapshot(): Promise<void> {
  started ??= load();
  return started;
}

export function reloadSnapshot(): Promise<void> {
  started = load(true);
  return started;
}

async function loadCatalog(): Promise<Catalog> {
  const years = await queryObjects<{ y: number }>(
    'SELECT DISTINCT y::INTEGER AS y FROM (SELECT year AS y FROM observations UNION SELECT season_year FROM nests) WHERE y IS NOT NULL ORDER BY y DESC',
  );
  const species = await queryObjects<{ code: string; label_fr: string }>('SELECT code, label_fr FROM species ORDER BY code');
  const deps = await queryObjects<{ code: string; name: string; region_code: string; region_name: string }>(
    'SELECT code, name, region_code, region_name FROM departements ORDER BY code',
  );
  const codeRows = await queryObjects<{ list: string; code: string; label_fr: string }>('SELECT list, code, label_fr FROM codes');
  const codes: Record<string, Record<string, string>> = {};
  for (const row of codeRows) (codes[row.list] ??= {})[row.code] = row.label_fr;
  const used = await queryObjects<{ code: string }>(
    'SELECT DISTINCT departement_code AS code FROM (SELECT departement_code FROM observations UNION ALL SELECT departement_code FROM nests) WHERE departement_code IS NOT NULL',
  );
  const usedCodes = new Set(used.map((r) => r.code));
  const withData = deps.filter((d) => usedCodes.has(d.code));
  const listed = withData.length ? withData : deps;
  const regions = new Map<string, string>();
  for (const d of listed) regions.set(d.region_code, d.region_name);
  return {
    years: years.map((r) => r.y),
    species: species.map((s) => ({ value: s.code, label: s.label_fr })),
    regions: [...regions].map(([value, label]) => ({ value, label })),
    departements: listed.map((d) => ({ value: d.code, label: `${d.code} ${d.name}`, region: d.region_code })),
    sectors: (snapshot.sectorsGeo?.features ?? [])
      .map((f) => ({ value: String(f.properties?.id ?? ''), label: String(f.properties?.name ?? f.properties?.id ?? '') }))
      .filter((o) => o.value)
      .sort((a, b) => a.label.localeCompare(b.label, 'fr')),
    codes,
  };
}

export function departementLabel(code: string | null): string {
  if (code === null) return '-';
  return snapshot.catalog?.departements.find((d) => d.value === code)?.label ?? code;
}

export function codeLabel(list: string, code: string | null): string {
  if (code === null) return '-';
  return snapshot.catalog?.codes[list]?.[code] ?? code;
}
