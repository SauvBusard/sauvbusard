export type ExportExt = 'csv' | 'png' | 'parquet';

export function slug(text: string): string {
  return text
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
}

export function parisDay(date: Date): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Paris', year: 'numeric', month: '2-digit', day: '2-digit' }).format(date);
}

export function exportFileName(object: string, filters: string | readonly string[] | null | undefined, ext: ExportExt, date: Date = new Date()): string {
  const list = typeof filters === 'string' ? [filters] : (filters ?? []);
  const middle = slug(list.filter(Boolean).join(' ')).slice(0, 60).replace(/-+$/, '') || 'tous';
  return `sauvbusard_${slug(object) || 'export'}_${middle}_${parisDay(date)}.${ext}`;
}

export const NOTHING_TO_EXPORT = 'Rien à exporter : aucune donnée ne correspond aux filtres.';
export const NOT_READY_TO_EXPORT = 'Rien à exporter : les données ne sont pas encore chargées.';

export function exportDisabledReason(count: number | null | undefined, loading = false): string | null {
  if (loading) return NOT_READY_TO_EXPORT;
  return count === 0 ? NOTHING_TO_EXPORT : null;
}

export function objectOf(legacy: string): string {
  return legacy.replace(/^sauvbusard[-_]/, '');
}

export function scopeOf(subtitle: string | undefined): string[] {
  return subtitle ? [subtitle.split(' · n = ')[0]!] : [];
}
