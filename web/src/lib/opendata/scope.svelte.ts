import { readParams, setParams, type HistoryMode } from '../url';
import type { Cross, Filters } from './queries';
import { parseScope, SCOPE_KEYS, scopeParams, type ScopeState } from './scopeUrl';
import { catalogDepartements, snapshot } from './snapshot.svelte';

export const scope = $state<ScopeState>({ year: null, species: [], region: '', departement: '', sector: '', cross: {}, compare: false, outside: false, territory: [] });

let defaultYear: number | null = null;
let listening = false;

function assign(next: ScopeState): void {
  scope.year = next.year;
  scope.species = next.species;
  scope.region = next.region;
  scope.departement = next.departement;
  scope.sector = next.sector;
  scope.cross = next.cross;
  scope.compare = next.compare;
  scope.outside = next.outside;
}

function readUrl(): void {
  assign(parseScope(readParams(), defaultYear));
}

$effect.root(() => {
  $effect(() => {
    if (snapshot.status !== 'idle') return;
    defaultYear = null;
    assign(parseScope(new URLSearchParams(), null));
  });
});

export function initScope(): void {
  defaultYear = snapshot.catalog?.years[0] ?? null;
  scope.territory = snapshot.catalog?.territory ?? [];
  readUrl();
  if (!listening) {
    listening = true;
    window.addEventListener('popstate', readUrl);
  }
}

export function ensureScopeUrl(): void {
  const params = readParams();
  if (SCOPE_KEYS.some((k) => params.has(k))) return;
  setParams(scopeParams(scope, defaultYear), 'replace');
}

function commit(mode: HistoryMode): void {
  setParams(scopeParams(scope, defaultYear), mode);
}

export function updateScope(patch: Partial<ScopeState>, mode: HistoryMode = 'push'): void {
  Object.assign(scope, patch);
  if (patch.outside !== undefined) {
    scope.region = '';
    scope.departement = '';
    scope.cross = {};
  }
  const dep = catalogDepartements(scope.outside).find((d) => d.value === scope.departement);
  if (patch.region !== undefined && dep && scope.region && dep.region !== scope.region) scope.departement = '';
  if (patch.departement && dep) scope.region = dep.region;
  commit(mode);
}

export function setCross<K extends keyof Cross>(key: K, value: Cross[K] | null): void {
  const next: Cross = { ...scope.cross };
  if (value === null || value === undefined) delete next[key];
  else next[key] = value;
  scope.cross = next;
  commit('push');
}

export function clearCross(): void {
  scope.cross = {};
  commit('push');
}

export function resetScope(): void {
  assign(parseScope(new URLSearchParams(), defaultYear));
  commit('push');
}

export function currentFilters(): Filters {
  return $state.snapshot(scope) as Filters;
}

export function isDefaultScope(): boolean {
  const base = parseScope(new URLSearchParams(), defaultYear);
  const { territory: _territory, ...current } = $state.snapshot(scope);
  return JSON.stringify(current) === JSON.stringify(base);
}
