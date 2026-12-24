import { fieldLabel } from '../glossary';
import { formatDate, formatInt } from '../ui/format';
import type { Filters } from './queries';
import type { Catalog } from './snapshot.svelte';

export function scopeParts(f: Filters, catalog: Catalog | null, opts: { year?: boolean } = {}): string[] {
  const parts: string[] = [];
  if (opts.year !== false) parts.push(f.year === null ? 'Toutes les saisons' : `Saison ${f.year}`);
  parts.push(f.species.length ? f.species.map((s) => catalog?.species.find((o) => o.value === s)?.label ?? s).join(', ') : 'Toutes les espèces');
  if (f.outside) parts.push('Hors territoire');
  const regions = [...(catalog?.regions ?? []), ...(catalog?.outsideRegions ?? [])];
  const departements = [...(catalog?.departements ?? []), ...(catalog?.outsideDepartements ?? [])];
  if (f.region) parts.push(regions.find((o) => o.value === f.region)?.label ?? f.region);
  if (f.departement) parts.push(departements.find((o) => o.value === f.departement)?.label ?? f.departement);
  if (f.sector) parts.push(catalog?.sectors.find((o) => o.value === f.sector)?.label ?? f.sector);
  const { week, habitat, departement } = f.cross;
  if (week) parts.push(week[0] === week[1] ? `semaine ${week[0]}` : `semaines ${week[0]}-${week[1]}`);
  if (habitat) parts.push(`${fieldLabel('habitat').toLowerCase()} ${catalog?.codes.habitat?.[habitat] ?? habitat}`);
  if (departement) parts.push(`département ${departement}`);
  return parts;
}

function agree(label: string, value: number): string {
  if (value >= 2) return label;
  return label.replace(/^(\S+?)s\b/, '$1').replace(/\bterminés\b/, 'terminé');
}

export function subtitleOf(f: Filters, catalog: Catalog | null, n: { label: string; value: number }[], generatedAt: string | null, opts: { year?: boolean } = {}): string {
  const sizes = n.map((s) => `${formatInt(s.value)} ${agree(s.label, s.value)}`).join(', ');
  return `${scopeParts(f, catalog, opts).join(' · ')} · n = ${sizes} · Données du ${formatDate(generatedAt)}`;
}
