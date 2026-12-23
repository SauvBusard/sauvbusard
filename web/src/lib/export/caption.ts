import type { Filters } from '../url/core';
import { formatDate, formatInt } from '../ui/format';

export interface PngMeta {
  title: string;
  filters?: string[];
  n?: number | null;
  date?: Date;
}

export type FilterLabels = Partial<Record<'esp' | 'statut' | 'culture' | 'protection' | 'accord', Record<string, string>>>;

export function describeFilters(filters: Partial<Filters>, labels: FilterLabels = {}): string[] {
  const out: string[] = [];
  const list = (key: keyof FilterLabels, title: string) => {
    const values = filters[key];
    if (values?.length) out.push(`${title} : ${values.map((v) => labels[key]?.[v] ?? v).join(', ')}`);
  };
  list('esp', 'Espèces');
  list('statut', 'Statuts');
  list('culture', 'Types de culture');
  list('protection', 'Protections');
  list('accord', 'Accords');
  if (filters.annee) out.push(`Saison ${filters.annee}`);
  if (filters.du && filters.au) out.push(`Du ${formatDate(filters.du)} au ${formatDate(filters.au)}`);
  else if (filters.du) out.push(`Depuis le ${formatDate(filters.du)}`);
  else if (filters.au) out.push(`Jusqu’au ${formatDate(filters.au)}`);
  if (filters.indice === '3') out.push('Comportement : cris d’alarme ou plus (indice 3 et plus)');
  if (filters.indice === '0') out.push('Comportement : hors période de nidification (indice 0)');
  if (filters.dep) out.push(`Département ${filters.dep}`);
  if (filters.reg) out.push(`Région ${filters.reg}`);
  if (filters.marque) out.push(`Marque ${filters.marque}`);
  if (filters.mes) out.push('Mes données');
  if (filters.medias) out.push('Avec médias');
  if (filters.q) out.push(`Recherche « ${filters.q} »`);
  return out;
}

export function wrapText(measure: (text: string) => number, text: string, maxWidth: number): string[] {
  const lines: string[] = [];
  let line = '';
  for (const word of text.split(/\s+/).filter(Boolean)) {
    const next = line ? `${line} ${word}` : word;
    if (line && measure(next) > maxWidth) {
      lines.push(line);
      line = word;
    } else line = next;
  }
  if (line) lines.push(line);
  return lines;
}

export function footerText(meta: PngMeta): string {
  const parts: string[] = [];
  if (meta.n !== null && meta.n !== undefined) parts.push(`n = ${formatInt(meta.n)}`);
  parts.push(`Données du ${formatDate(meta.date ?? new Date())}`);
  parts.push('SauvBusard');
  return parts.join(' · ');
}

export interface CaptionLayout {
  titleLines: string[];
  filterLines: string[];
  footer: string;
  headerHeight: number;
  footerHeight: number;
  pad: number;
}

export function layoutCaption(meta: PngMeta, width: number, measure: (text: string, bold: boolean) => number, scale = 1): CaptionLayout {
  const pad = 16 * scale;
  const inner = width - 2 * pad;
  const titleLines = wrapText((t) => measure(t, true), meta.title, inner);
  const filterText = meta.filters?.length ? meta.filters.join(' · ') : 'Aucun filtre';
  const filterLines = wrapText((t) => measure(t, false), filterText, inner);
  const headerHeight = pad + titleLines.length * 26 * scale + filterLines.length * 20 * scale + pad / 2;
  return { titleLines, filterLines, footer: footerText(meta), headerHeight, footerHeight: 32 * scale, pad };
}
