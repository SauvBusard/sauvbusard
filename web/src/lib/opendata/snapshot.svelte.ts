import type { FeatureCollection } from 'geojson';
import { loadTables, queryObjects, resetDb } from './duckdb';
import { failureOf, messageOf, snapshotFetch, SnapshotAccessError, type AccessFailure } from './access';
import { session } from '../session/index.svelte';
import { config } from '../../app/config';
import type { SnapshotManifest } from './schema';
import { loadFullReference } from '../table/reference.svelte';

export interface Option {
  value: string;
  label: string;
}

export interface Catalog {
  years: number[];
  species: Option[];
  regions: Option[];
  departements: (Option & { region: string })[];
  outsideRegions: Option[];
  outsideDepartements: (Option & { region: string })[];
  territory: string[];
  sectors: Option[];
  codes: Record<string, Record<string, string>>;
}

export const snapshot = $state({
  status: 'idle' as 'idle' | 'loading' | 'ready' | 'error',
  error: '',
  failure: null as AccessFailure | null,
  failedFile: '',
  manifest: null as SnapshotManifest | null,
  baseUrl: '',
  catalog: null as Catalog | null,
  departementsGeo: null as FeatureCollection | null,
  sectorsGeo: null as FeatureCollection | null,
});

let started: Promise<void> | null = null;
let generation = 0;
let owner: string | null = null;

async function load(fresh = false): Promise<void> {
  const mine = ++generation;
  snapshot.status = 'loading';
  snapshot.failure = null;
  snapshot.failedFile = '';
  const baseUrl = config.snapshotUrl();
  snapshot.baseUrl = baseUrl;
  const file = (name: string) => snapshotFetch(new URL(name, baseUrl), name, fresh);
  const optional = async (name: string): Promise<FeatureCollection | null> => {
    try {
      return (await (await file(name)).json()) as FeatureCollection;
    } catch (e) {
      if (e instanceof SnapshotAccessError && e.status === 404) return null;
      throw e;
    }
  };
  try {
    owner = session.me?.id ?? null;
    const [manifest, departementsGeo, sectorsGeo] = await Promise.all([
      file('manifest.json').then((r) => r.json() as Promise<SnapshotManifest>),
      optional('departements.geojson'),
      optional('sectors.geojson'),
    ]);
    if (mine !== generation) return;
    snapshot.manifest = manifest;
    snapshot.departementsGeo = departementsGeo;
    snapshot.sectorsGeo = sectorsGeo;
    await loadTables(async (name) => (await file(name)).arrayBuffer());
    if (mine !== generation) return;
    snapshot.catalog = await loadCatalog();
    if (mine !== generation) return;
    snapshot.status = 'ready';
  } catch (e) {
    if (mine !== generation) return;
    snapshot.failure = failureOf(e);
    snapshot.failedFile = e instanceof SnapshotAccessError ? e.file : '';
    snapshot.error = messageOf(e);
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

export async function clearSnapshot(): Promise<void> {
  generation++;
  started = null;
  owner = null;
  snapshot.status = 'idle';
  snapshot.error = '';
  snapshot.failure = null;
  snapshot.failedFile = '';
  snapshot.manifest = null;
  snapshot.catalog = null;
  snapshot.departementsGeo = null;
  snapshot.sectorsGeo = null;
  await resetDb();
}

$effect.root(() => {
  $effect(() => {
    const id = session.status === 'authenticated' ? (session.me?.id ?? null) : null;
    if (snapshot.status !== 'idle' && (id === null || id !== owner)) void clearSnapshot();
  });
});

if (typeof window !== 'undefined') {
  window.addEventListener('pageshow', (event) => {
    if (event.persisted && snapshot.status !== 'idle') window.location.reload();
  });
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
  const { plainSnapshotCode } = await import('../glossary');
  for (const row of codeRows) (codes[row.list] ??= {})[row.code] = plainSnapshotCode(row.list, row.code) ?? row.label_fr;
  const used = await queryObjects<{ code: string }>(
    'SELECT DISTINCT departement_code AS code FROM (SELECT departement_code FROM observations UNION ALL SELECT departement_code FROM nests) WHERE departement_code IS NOT NULL',
  );
  const usedCodes = new Set(used.map((r) => r.code));
  const territory = (await loadFullReference())?.territory?.departements ?? [];
  const withData = deps.filter((d) => usedCodes.has(d.code));
  const inside = (d: { code: string }) => territory.length === 0 || territory.includes(d.code);
  const pool = withData.length ? withData : deps;
  const listed = pool.filter(inside);
  const outsideListed = territory.length ? withData.filter((d) => !inside(d)) : [];
  const regionsOf = (list: typeof deps) => {
    const regions = new Map<string, string>();
    for (const d of list) regions.set(d.region_code, d.region_name);
    return [...regions].map(([value, label]) => ({ value, label }));
  };
  const depsOf = (list: typeof deps) => list.map((d) => ({ value: d.code, label: `${d.code} ${d.name}`, region: d.region_code }));
  return {
    years: years.map((r) => r.y),
    species: species.map((s) => ({ value: s.code, label: s.label_fr })),
    regions: regionsOf(listed),
    departements: depsOf(listed),
    outsideRegions: regionsOf(outsideListed),
    outsideDepartements: depsOf(outsideListed),
    territory,
    sectors: (snapshot.sectorsGeo?.features ?? [])
      .map((f) => ({ value: String(f.properties?.id ?? ''), label: String(f.properties?.name ?? f.properties?.id ?? '') }))
      .filter((o) => o.value)
      .sort((a, b) => a.label.localeCompare(b.label, 'fr')),
    codes,
  };
}

export function catalogDepartements(outside: boolean): Catalog['departements'] {
  return (outside ? snapshot.catalog?.outsideDepartements : snapshot.catalog?.departements) ?? [];
}

export function catalogRegions(outside: boolean): Option[] {
  return (outside ? snapshot.catalog?.outsideRegions : snapshot.catalog?.regions) ?? [];
}

export function departementLabel(code: string | null): string {
  if (code === null) return '-';
  const c = snapshot.catalog;
  return c?.departements.find((d) => d.value === code)?.label ?? c?.outsideDepartements.find((d) => d.value === code)?.label ?? code;
}

export function codeLabel(list: string, code: string | null): string {
  if (code === null) return '-';
  return snapshot.catalog?.codes[list]?.[code] ?? code;
}
