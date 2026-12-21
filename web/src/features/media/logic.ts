import type { MediaItem } from '../../lib/media/types';
import { mediaId } from '../../lib/media/types';
import { formatLongDate } from '../../lib/ui/format';

export interface Filters {
  species: string[];
  from: string;
  to: string;
  type: '' | 'photo' | 'video';
  mine: boolean;
}

export const EMPTY_FILTERS: Filters = { species: [], from: '', to: '', type: '', mine: false };

const DATE = /^\d{4}-\d{2}-\d{2}$/;

export function filtersFromSearch(search: string): Filters {
  const p = new URLSearchParams(search);
  const type = p.get('type');
  const from = p.get('du') ?? '';
  const to = p.get('au') ?? '';
  return {
    species: (p.get('espece') ?? '').split(',').filter(Boolean),
    from: DATE.test(from) ? from : '',
    to: DATE.test(to) ? to : '',
    type: type === 'photo' || type === 'video' ? type : '',
    mine: p.get('mine') === '1',
  };
}

export function filtersToParams(f: Filters): Record<string, string | null> {
  return {
    espece: f.species.length ? f.species.join(',') : null,
    du: f.from || null,
    au: f.to || null,
    type: f.type || null,
    mine: f.mine ? '1' : null,
  };
}

export function filtersToQuery(f: Filters, cursor: string | null, limit = 60): Record<string, string | number | boolean | null> {
  return {
    species: f.species.length ? f.species.join(',') : null,
    from: f.from || null,
    to: f.to || null,
    type: f.type || null,
    mine: f.mine ? true : null,
    limit,
    cursor,
  };
}

export function isFiltered(f: Filters): boolean {
  return f.species.length > 0 || !!f.from || !!f.to || !!f.type || f.mine;
}

export interface DayGroup {
  date: string;
  items: MediaItem[];
}

export function groupByDay(items: MediaItem[]): DayGroup[] {
  const groups: DayGroup[] = [];
  for (const item of items) {
    const last = groups[groups.length - 1];
    if (last && last.date === item.date) last.items.push(item);
    else groups.push({ date: item.date, items: [item] });
  }
  return groups;
}

export function mergePage(existing: MediaItem[], incoming: MediaItem[]): MediaItem[] {
  const seen = new Set(existing.map(mediaId));
  return [...existing, ...incoming.filter((i) => !seen.has(mediaId(i)))];
}

export function authorIdOf(item: MediaItem): string | null {
  return (item.photo?.author_id ?? item.video?.author_id) ?? null;
}

export function isSelectable(item: MediaItem, meId: string | null | undefined): boolean {
  return !!meId && authorIdOf(item) === meId;
}

export function toggleSelected(selected: ReadonlySet<string>, id: string): Set<string> {
  const next = new Set(selected);
  if (next.has(id)) next.delete(id);
  else next.add(id);
  return next;
}

export function countLabel(n: number, more: boolean): string {
  if (n === 0) return 'Aucun média';
  const base = n === 1 ? '1 média' : `${n} médias`;
  return more ? `${base} chargés` : base;
}

export function captionOf(label: string): string {
  return label.replace(/\b(\d{4}-\d{2}-\d{2})\b/g, (iso) => formatLongDate(`${iso}T12:00:00`));
}
