export type HistoryMode = 'push' | 'replace';

export const MAX_URL_LENGTH = 2000;
export const MAX_SELECTION = 50;
export const COALESCE_MS = 600;

export type ParamKind = 'list' | 'ordered' | 'date' | 'int' | 'enum' | 'flag' | 'text' | 'id' | 'view' | 'ratio' | 'sel' | 'fiche';

export interface ParamSpec {
  kind: ParamKind;
  values?: readonly string[];
  default?: string;
  max?: number;
}

const ID = /^[A-Za-z0-9_-]{1,64}$/;

export const PASSTHROUGH = ['suite', 'raison'] as const;

export const PARAMS: Record<string, ParamSpec> = {
  esp: { kind: 'list' },
  du: { kind: 'date' },
  au: { kind: 'date' },
  annee: { kind: 'int' },
  statut: { kind: 'list' },
  indice: { kind: 'enum', values: ['0', '3'] },
  dep: { kind: 'text', max: 3 },
  reg: { kind: 'text', max: 3 },
  secteur: { kind: 'id' },
  culture: { kind: 'list' },
  protection: { kind: 'list' },
  accord: { kind: 'list' },
  marque: { kind: 'text', max: 32 },
  auteur: { kind: 'id' },
  mes: { kind: 'flag' },
  medias: { kind: 'flag' },
  q: { kind: 'text', max: 128 },
  tri: { kind: 'ordered' },
  cols: { kind: 'ordered' },
  sel: { kind: 'sel' },
  fiche: { kind: 'fiche' },
  vue: { kind: 'view' },
  fond: { kind: 'enum', values: ['plan', 'ortho'], default: 'plan' },
  couches: { kind: 'list' },
  partage: { kind: 'ratio' },
  onglet: { kind: 'enum', values: ['chronologie', 'poussins', 'medias', 'protection', 'historique', 'chicks', 'media', 'history', 'form'] },
  media: { kind: 'id' },
  liste: { kind: 'enum', values: ['nids'] },
  emprise: { kind: 'flag' },
  marquage: { kind: 'list' },
  sexe: { kind: 'list' },
  type: { kind: 'enum', values: ['photo', 'video'] },
  role: { kind: 'enum', values: ['observer', 'coordinator', 'admin'] },
  carte: { kind: 'enum', values: ['not_required', 'missing', 'submitted', 'verified', 'requested'] },
  journal: { kind: 'enum', values: ['actions', 'acces'], default: 'actions' },
  cible: { kind: 'enum', values: ['observation', 'nest', 'export'] },
  cibleid: { kind: 'text', max: 300 },
};

const registered: Record<string, ParamSpec> = {};

export function registerParam(key: string, spec: ParamSpec): void {
  registered[key] = spec;
}

export function specOf(key: string): ParamSpec | undefined {
  return registered[key] ?? PARAMS[key];
}

export function isKnownKey(key: string): boolean {
  return specOf(key) !== undefined || (PASSTHROUGH as readonly string[]).includes(key);
}

function isDate(value: string): boolean {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
  if (!m) return false;
  const [y, mo, d] = [Number(m[1]), Number(m[2]), Number(m[3])];
  const date = new Date(Date.UTC(y, mo - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === mo - 1 && date.getUTCDate() === d;
}

function round(value: number, digits: number): string {
  return String(Number(value.toFixed(digits)));
}

export interface MapView {
  lon: number;
  lat: number;
  zoom: number;
}

export function encodeView(view: MapView): string {
  return `${view.lon.toFixed(4)},${view.lat.toFixed(4)},${view.zoom.toFixed(1)}`;
}

export function decodeView(value: string | null | undefined): MapView | null {
  const parts = value?.split(',') ?? [];
  if (parts.length !== 3 || parts.some((p) => !/^-?\d+(\.\d+)?$/.test(p))) return null;
  const [lon, lat, zoom] = parts.map(Number) as [number, number, number];
  if (lon < -180 || lon > 180 || lat < -90 || lat > 90 || zoom < 0 || zoom > 24) return null;
  return { lon: Number(lon.toFixed(4)), lat: Number(lat.toFixed(4)), zoom: Number(zoom.toFixed(1)) };
}

export type SelKind = 'o' | 'n';

export interface SelItem {
  kind: SelKind;
  id: string;
}

export function encodeSel(items: SelItem[]): string | null {
  if (items.length === 0) return '';
  if (items.length > MAX_SELECTION) return null;
  const text = items.map((i) => `${i.kind}:${i.id}`).join(',');
  return text.length > MAX_URL_LENGTH - 400 ? null : text;
}

export function decodeSel(value: string | null | undefined): SelItem[] {
  const out: SelItem[] = [];
  const seen = new Set<string>();
  for (const part of value?.split(',') ?? []) {
    const m = /^([on]):(.+)$/.exec(part);
    if (!m || !ID.test(m[2]!) || seen.has(part)) continue;
    seen.add(part);
    out.push({ kind: m[1] as SelKind, id: m[2]! });
    if (out.length === MAX_SELECTION) break;
  }
  return out;
}

export function encodeList(items: readonly string[]): string {
  return items.join(',');
}

export function decodeList(value: string | null | undefined): string[] {
  return value ? value.split(',').filter(Boolean) : [];
}

export function normalizeValue(key: string, raw: string | null | undefined, spec: ParamSpec | undefined = specOf(key)): string | null {
  if (raw === null || raw === undefined || raw === '' || !spec) return null;
  let value: string | null = null;
  switch (spec.kind) {
    case 'list':
    case 'ordered': {
      const valid = (i: string) => (spec.values ? spec.values.includes(i) : /^-?[A-Za-z0-9_]{1,32}$/.test(i));
      const items = decodeList(raw).filter(valid);
      if (items.length === 0) return null;
      const unique = [...new Set(items)];
      value = encodeList(spec.kind === 'list' ? unique.sort() : unique);
      break;
    }
    case 'date':
      value = isDate(raw) ? raw : null;
      break;
    case 'int':
      value = /^\d{1,4}$/.test(raw) ? String(Number(raw)) : null;
      break;
    case 'enum':
      value = spec.values?.includes(raw) ? raw : null;
      break;
    case 'flag':
      value = raw === '1' ? '1' : null;
      break;
    case 'text':
      value = raw.trim() && raw.length <= (spec.max ?? 128) ? raw.trim() : null;
      break;
    case 'id':
      value = ID.test(raw) ? raw : null;
      break;
    case 'view': {
      const view = decodeView(raw);
      value = view ? encodeView(view) : null;
      break;
    }
    case 'ratio': {
      if (raw === 'carte' || raw === 'tableau') value = raw;
      else if (/^\d?\.?\d+$/.test(raw)) {
        const n = Number(raw);
        value = n >= 0.2 && n <= 0.8 ? round(n, 2) : null;
      }
      break;
    }
    case 'sel': {
      const items = decodeSel(raw);
      value = items.length > 0 ? encodeSel(items) : null;
      break;
    }
    case 'fiche': {
      const m = /^([onum]):(.+)$/.exec(raw);
      value = m && ID.test(m[2]!) ? raw : null;
      break;
    }
  }
  if (value === null || value === (spec.default ?? null)) return null;
  return value;
}

export interface CanonicalOptions {
  defaults?: Record<string, string>;
  strict?: boolean;
}

export function canonicalSearch(params: URLSearchParams, options: CanonicalOptions = {}): string {
  const entries: [string, string][] = [];
  for (const [key, raw] of params.entries()) {
    if (!isKnownKey(key)) {
      if (!options.strict && raw !== '') entries.push([key, raw]);
      continue;
    }
    const spec = specOf(key);
    if (!spec) {
      if (raw !== '') entries.push([key, raw]);
      continue;
    }
    const value = normalizeValue(key, raw, options.defaults?.[key] === undefined ? spec : { ...spec, default: options.defaults[key] });
    if (value !== null) entries.push([key, value]);
  }
  entries.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  const unique = entries.filter(([key], i) => entries.findIndex(([k]) => k === key) === i);
  const text = new URLSearchParams(unique).toString();
  return text ? `?${text}` : '';
}

export interface Location {
  pathname: string;
  search: string;
  hash: string;
}

export interface HistoryHost {
  location(): Location;
  push(url: string): void;
  replace(url: string): void;
  emit(): void;
  now(): number;
}

export type Changes = Record<string, string | null | undefined>;

const href = (l: Location) => `${l.pathname}${l.search}${l.hash}`;

export class UrlWriter {
  private lastWriteAt: number | null = null;
  private lastWriteUrl: string | null = null;

  constructor(private readonly host: HistoryHost) {}

  params(): URLSearchParams {
    return new URLSearchParams(this.host.location().search);
  }

  set(changes: Changes, mode: HistoryMode = 'push', defaults?: Record<string, string>): void {
    const location = this.host.location();
    const params = new URLSearchParams(location.search);
    for (const [key, value] of Object.entries(changes)) {
      if (value === null || value === undefined || value === '') params.delete(key);
      else params.set(key, value);
    }
    let search = canonicalSearch(params, { defaults });
    if (`${location.pathname}${search}${location.hash}`.length > MAX_URL_LENGTH && params.has('sel')) {
      params.delete('sel');
      search = canonicalSearch(params, { defaults });
    }
    const next = `${location.pathname}${search}${location.hash}`;
    const current = href(location);
    if (next === current) return;
    const now = this.host.now();
    const continuing = mode === 'push' && this.lastWriteAt !== null && now - this.lastWriteAt < COALESCE_MS && this.lastWriteUrl === current;
    if (mode === 'push' && !continuing) this.host.push(next);
    else this.host.replace(next);
    if (mode === 'push') this.lastWriteAt = now;
    this.lastWriteUrl = next;
    this.host.emit();
  }

  normalize(): void {
    const location = this.host.location();
    const search = canonicalSearch(new URLSearchParams(location.search), { strict: true });
    const next = `${location.pathname}${search}${location.hash}`;
    if (next === href(location)) return;
    this.host.replace(next);
    this.lastWriteUrl = next;
    this.host.emit();
  }
}

export interface Filters {
  esp: string[];
  du: string | null;
  au: string | null;
  annee: number | null;
  statut: string[];
  indice: '0' | '3' | null;
  dep: string | null;
  reg: string | null;
  secteur: string | null;
  culture: string[];
  protection: string[];
  accord: string[];
  marque: string | null;
  auteur: string | null;
  mes: boolean;
  medias: boolean;
  q: string | null;
}

export const emptyFilters = (): Filters => ({
  esp: [], du: null, au: null, annee: null, statut: [], indice: null, dep: null, reg: null, secteur: null,
  culture: [], protection: [], accord: [], marque: null, auteur: null, mes: false, medias: false, q: null,
});

const FILTER_LISTS = ['esp', 'statut', 'culture', 'protection', 'accord'] as const;
const FILTER_TEXTS = ['du', 'au', 'dep', 'reg', 'secteur', 'marque', 'auteur', 'q'] as const;

export function readFilters(params: URLSearchParams): Filters {
  const out = emptyFilters();
  for (const key of FILTER_LISTS) out[key] = decodeList(normalizeValue(key, params.get(key)));
  for (const key of FILTER_TEXTS) out[key] = normalizeValue(key, params.get(key));
  const annee = normalizeValue('annee', params.get('annee'));
  out.annee = annee === null ? null : Number(annee);
  out.indice = normalizeValue('indice', params.get('indice')) as Filters['indice'];
  out.mes = normalizeValue('mes', params.get('mes')) === '1';
  out.medias = normalizeValue('medias', params.get('medias')) === '1';
  return out;
}

export function filtersToChanges(filters: Partial<Filters>): Changes {
  const changes: Changes = {};
  for (const [key, value] of Object.entries(filters)) {
    if (Array.isArray(value)) changes[key] = value.length ? encodeList(value) : null;
    else if (typeof value === 'boolean') changes[key] = value ? '1' : null;
    else changes[key] = value === null || value === undefined ? null : String(value);
  }
  return changes;
}
