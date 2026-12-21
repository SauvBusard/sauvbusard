import type { Filters } from './queries';
import { snapshot } from './snapshot.svelte';

export const filters = $state<Filters>({ year: null, species: '', region: '', departement: '' });

let initialised = false;

export function initFilters(): void {
  if (initialised || !snapshot.catalog) return;
  initialised = true;
  filters.year = snapshot.catalog.years[0] ?? null;
}

export function setRegion(code: string): void {
  filters.region = code;
  const dep = snapshot.catalog?.departements.find((d) => d.value === filters.departement);
  if (dep && code && dep.region !== code) filters.departement = '';
}

export function setDepartement(code: string): void {
  filters.departement = code;
  const dep = snapshot.catalog?.departements.find((d) => d.value === code);
  if (dep) filters.region = dep.region;
}

export function filterKey(f: Filters, withYear = true): string {
  return JSON.stringify([withYear ? f.year : null, f.species, f.region, f.departement]);
}
