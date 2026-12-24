import { fieldMessage } from '../../../lib/session/problem';
import { TAG_STATUS_SHORT } from '../../../lib/table/tagstatus';
import { uuidv7 } from '../ids';

export type FieldKey =
  | 'date'
  | 'time'
  | 'lat'
  | 'lon'
  | 'species'
  | 'sex'
  | 'breeding_index'
  | 'tag_status'
  | 'wing_tag_code'
  | 'count'
  | 'notes';

export const FIELDS: FieldKey[] = ['date', 'time', 'lat', 'lon', 'species', 'sex', 'breeding_index', 'tag_status', 'wing_tag_code', 'count', 'notes'];

export const FIELD_LABEL: Record<FieldKey, string> = {
  date: 'Date',
  time: 'Heure',
  lat: 'Latitude',
  lon: 'Longitude',
  species: 'Espèce',
  sex: 'Sexe/âge',
  breeding_index: 'Indice',
  tag_status: 'Marquage',
  wing_tag_code: 'Marque',
  count: 'Effectif',
  notes: 'Notes',
};

export interface CodeLabel {
  code: string;
  label_fr: string;
}

export interface SeriesRef {
  species: { code: string; label_fr: string; national_code: string | null; map_abbr: string; scientific_name?: string }[];
  sexes: CodeLabel[];
  tag_statuses: CodeLabel[];
  breeding_indices: { code: number; label_fr: string }[];
}

export type Cells = Record<FieldKey, string>;

export interface SeriesRow {
  id: string;
  cells: Cells;
  serverErrors: Partial<Record<FieldKey, string>>;
  rowError: string | null;
}

export function emptyCells(): Cells {
  return Object.fromEntries(FIELDS.map((f) => [f, ''])) as Cells;
}

export function newRow(cells: Partial<Cells> = {}): SeriesRow {
  return { id: uuidv7(), cells: { ...emptyCells(), ...cells }, serverErrors: {}, rowError: null };
}

export function isBlank(row: SeriesRow): boolean {
  return FIELDS.every((f) => row.cells[f].trim() === '');
}

export function norm(text: string): string {
  return text
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase()
    .replace(/[^a-z0-9?]+/g, ' ')
    .trim();
}

export function parseTsv(text: string): string[][] {
  const clean = text.replace(/^\uFEFF/, '');
  const firstLine = clean.split(/\r?\n/, 1)[0] ?? '';
  const sep = clean.includes('\t') ? '\t' : firstLine.includes(';') ? ';' : ',';
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = '';
  let quoted = false;
  let i = 0;
  const endCell = () => {
    row.push(cell);
    cell = '';
  };
  const endRow = () => {
    endCell();
    rows.push(row);
    row = [];
  };
  while (i < clean.length) {
    const ch = clean[i]!;
    if (quoted) {
      if (ch === '"') {
        if (clean[i + 1] === '"') {
          cell += '"';
          i++;
        } else quoted = false;
      } else cell += ch;
    } else if (ch === '"' && cell === '') quoted = true;
    else if (ch === sep) endCell();
    else if (ch === '\r') {
      if (clean[i + 1] === '\n') i++;
      endRow();
    } else if (ch === '\n') endRow();
    else cell += ch;
    i++;
  }
  if (cell !== '' || row.length) endRow();
  while (rows.length && rows[rows.length - 1]!.every((c) => c.trim() === '')) rows.pop();
  return rows;
}

const ALIASES: Record<FieldKey, string[]> = {
  date: ['date', 'jour', 'date observation', 'date de l observation', 'observed at', 'observed_at'],
  time: ['heure', 'hour', 'time', 'h'],
  lat: ['lat', 'latitude', 'y'],
  lon: ['lon', 'long', 'lng', 'longitude', 'x'],
  species: ['espece', 'species', 'sp', 'taxon'],
  sex: ['sexe', 'sexe age', 'sex', 'age', 'sexe et age'],
  breeding_index: ['indice', 'comportement', 'indice de reproduction', 'breeding index', 'breeding_index', 'indice nidification'],
  tag_status: ['marquage', 'tag status', 'statut marquage', 'statut du marquage'],
  wing_tag_code: ['marque', 'marque alaire', 'code marque', 'code de marque', 'wing tag', 'wing tag code'],
  count: ['effectif', 'nombre', 'nb', 'count', 'n'],
  notes: ['notes', 'note', 'remarques', 'remarque', 'commentaire', 'commentaires', 'observations'],
};

const ALIAS_LOOKUP = new Map<string, FieldKey>();
for (const f of FIELDS) for (const a of ALIASES[f]) ALIAS_LOOKUP.set(norm(a), f);

export function fieldForHeader(text: string): FieldKey | null {
  return ALIAS_LOOKUP.get(norm(text)) ?? null;
}

export interface ImportPlan {
  columns: (FieldKey | null)[];
  hasHeader: boolean;
  headers: string[];
  data: string[][];
  complete: boolean;
}

export function planImport(table: string[][]): ImportPlan | null {
  if (!table.length) return null;
  const width = Math.max(...table.map((r) => r.length));
  const first = table[0]!;
  const detected = first.map((c) => (c.trim() ? fieldForHeader(c) : null));
  const nonEmpty = first.filter((c) => c.trim()).length;
  const recognized = detected.filter((f) => f !== null).length;
  const isHeader = recognized >= 2 || (recognized >= 1 && nonEmpty === 1);
  if (isHeader) {
    const seen = new Set<FieldKey>();
    const columns = detected.map((f) => {
      if (!f || seen.has(f)) return null;
      seen.add(f);
      return f;
    });
    while (columns.length < width) columns.push(null);
    const complete = recognized === nonEmpty && columns.filter(Boolean).length === recognized;
    return { columns, hasHeader: true, headers: first, data: table.slice(1), complete };
  }
  const columns = Array.from({ length: width }, (_, i) => FIELDS[i] ?? null);
  return { columns, hasHeader: false, headers: [], data: table, complete: false };
}

export function withHeaderFlag(plan: ImportPlan, table: string[][], hasHeader: boolean): ImportPlan {
  return { ...plan, hasHeader, headers: hasHeader ? table[0] ?? [] : [], data: hasHeader ? table.slice(1) : table };
}

export function parseDate(raw: string): string | null {
  const text = raw.trim();
  let y: number, m: number, d: number;
  let match = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(text);
  if (match) [y, m, d] = [Number(match[1]), Number(match[2]), Number(match[3])];
  else {
    match = /^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2}|\d{4})$/.exec(text);
    if (!match) return null;
    d = Number(match[1]);
    m = Number(match[2]);
    y = Number(match[3]);
    if (match[3]!.length === 2) y += 2000;
  }
  const date = new Date(Date.UTC(y, m - 1, d));
  if (date.getUTCFullYear() !== y || date.getUTCMonth() !== m - 1 || date.getUTCDate() !== d) return null;
  return `${String(y).padStart(4, '0')}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
}

export function parseTime(raw: string): string | null {
  const match = /^(\d{1,2})\s*[:hH]\s*(\d{2})?(?::\d{2})?$/.exec(raw.trim());
  if (!match) return null;
  const h = Number(match[1]);
  const m = match[2] === undefined ? 0 : Number(match[2]);
  if (h > 23 || m > 59) return null;
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

export function parseNumber(raw: string): number | null {
  const text = raw.trim().replace(/\s/g, '').replace(',', '.');
  if (!/^-?\d+(\.\d+)?$/.test(text)) return null;
  return Number(text);
}

function levenshtein(a: string, b: string): number {
  const prev = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    let diag = prev[0]!;
    prev[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const keep = prev[j]!;
      prev[j] = Math.min(prev[j]! + 1, prev[j - 1]! + 1, diag + (a[i - 1] === b[j - 1] ? 0 : 1));
      diag = keep;
    }
  }
  return prev[b.length]!;
}

interface Option {
  code: string;
  label: string;
  hints: string[];
  aliases?: string[];
}

function speciesOptions(ref: SeriesRef): Option[] {
  return ref.species.map((s) => ({
    code: s.code,
    label: s.label_fr,
    hints: [s.map_abbr, s.national_code ?? '', s.scientific_name ?? ''].filter(Boolean),
  }));
}

const SEX_HINTS: Record<string, string[]> = { male: ['m', 'masc'], female: ['f', 'fem'], immature: ['imm', 'juv', 'juvenile'], unknown: ['?', 'ind', 'inconnu'], pair: ['couple', 'paire'] };

function listOptions(list: CodeLabel[], hints: Record<string, string[]> = {}): Option[] {
  return list.map((c) => ({ code: c.code, label: c.label_fr, hints: hints[c.code] ?? [] }));
}

function exact(options: Option[], raw: string): Option | null {
  const n = norm(raw);
  if (!n) return null;
  return options.find((o) => norm(o.code) === n || norm(o.label) === n || o.aliases?.some((a) => norm(a) === n)) ?? null;
}

function suggest(options: Option[], raw: string): Option | null {
  const n = norm(raw).replace(/\bst\b/g, 'saint').replace(/\bste\b/g, 'sainte');
  if (!n) return null;
  const byHint = options.filter((o) => o.hints.some((h) => norm(h) === n));
  if (byHint.length === 1) return byHint[0]!;
  const partial = options.filter((o) => {
    const label = norm(o.label);
    return n.length >= 3 && (label.includes(n) || n.includes(label));
  });
  if (partial.length === 1) return partial[0]!;
  let best: { option: Option; d: number } | null = null;
  let tie = false;
  for (const o of options) {
    for (const key of [o.code, o.label, ...o.hints]) {
      const k = norm(key);
      if (k.length < 3) continue;
      const d = levenshtein(n, k);
      if (d > Math.max(1, Math.floor(k.length / 4))) continue;
      if (!best || d < best.d) {
        best = { option: o, d };
        tie = false;
      } else if (d === best.d && o !== best.option) tie = true;
    }
  }
  return best && !tie ? best.option : null;
}

export type ListField = 'species' | 'sex' | 'tag_status';

export const LIST_FIELDS: ListField[] = ['species', 'sex', 'tag_status'];

function optionsFor(field: ListField, ref: SeriesRef): Option[] {
  if (field === 'species') return speciesOptions(ref);
  if (field === 'sex') return listOptions(ref.sexes, SEX_HINTS);
  return ref.tag_statuses.map((c) => ({ code: c.code, label: c.label_fr, hints: [], aliases: TAG_STATUS_SHORT[c.code] ?? [] }));
}

export function resolveListValue(field: ListField, raw: string, ref: SeriesRef): string | null {
  return exact(optionsFor(field, ref), raw)?.code ?? null;
}

export function suggestListValue(field: ListField, raw: string, ref: SeriesRef): { code: string; label: string } | null {
  const found = suggest(optionsFor(field, ref), raw);
  return found ? { code: found.code, label: found.label } : null;
}

export function labelFor(field: ListField, code: string, ref: SeriesRef): string {
  return optionsFor(field, ref).find((o) => o.code === code)?.label ?? code;
}

export function parseBreeding(raw: string): number | null {
  const match = /^\s*(\d)\b/.exec(raw);
  return match ? Number(match[1]) : null;
}

export function canonicalCell(field: FieldKey, raw: string, ref: SeriesRef): string {
  const text = raw.trim();
  if (!text) return '';
  switch (field) {
    case 'date': {
      const iso = parseDate(text);
      return iso ? `${iso.slice(8)}/${iso.slice(5, 7)}/${iso.slice(0, 4)}` : text;
    }
    case 'time':
      return parseTime(text) ?? text;
    case 'lat':
    case 'lon': {
      const n = parseNumber(text);
      return n === null ? text : String(n);
    }
    case 'species':
    case 'sex':
    case 'tag_status': {
      const code = resolveListValue(field, text, ref);
      return code ? labelFor(field, code, ref) : text;
    }
    case 'breeding_index': {
      const n = parseBreeding(text);
      return n === null ? text : String(n);
    }
    default:
      return text;
  }
}

export function importRows(plan: ImportPlan, ref: SeriesRef): SeriesRow[] {
  const rows: SeriesRow[] = [];
  for (const line of plan.data) {
    const cells: Partial<Cells> = {};
    plan.columns.forEach((field, i) => {
      if (field && line[i] !== undefined) cells[field] = canonicalCell(field, line[i]!, ref);
    });
    const row = newRow(cells);
    if (!isBlank(row)) rows.push(row);
  }
  return rows;
}

export interface ObservationRecord {
  id: string;
  created_at: string;
  updated_at: string;
  deleted_at: null;
  observed_at: string;
  lat: number;
  lon: number;
  location_source: 'map';
  gps_accuracy_m: null;
  species: string;
  sex: string;
  breeding_index: number;
  tag_status: string;
  wing_tag_code: string | null;
  ring_number: null;
  melanistic: false;
  count: number;
  notes: string;
  nest_id: null;
}

export interface Validation {
  errors: Partial<Record<FieldKey, string>>;
  record: ObservationRecord | null;
}

const FUTURE_TOLERANCE_MS = 5 * 60_000;

function listError(field: ListField, label: string, raw: string, ref: SeriesRef): string {
  const hint = suggestListValue(field, raw, ref);
  return `${label} « ${raw.trim()} » : choisir parmi la liste${hint ? ` ([${raw.trim()}→${hint.code}])` : ''}`;
}

export function validateRow(row: SeriesRow, ref: SeriesRef, now: number = Date.now()): Validation {
  const c = row.cells;
  const errors: Validation['errors'] = {};
  const dateText = c.date.trim();
  const date = dateText ? parseDate(dateText) : null;
  if (!dateText) errors.date = 'Date obligatoire';
  else if (!date) errors.date = 'Date invalide (jj/mm/aaaa)';
  const timeText = c.time.trim();
  const time = timeText ? parseTime(timeText) : null;
  if (!timeText) errors.time = 'Heure obligatoire';
  else if (!time) errors.time = 'Heure invalide (hh:mm)';

  let observedAt: string | null = null;
  if (date && time) {
    const [y, mo, d] = date.split('-').map(Number) as [number, number, number];
    const [h, mi] = time.split(':').map(Number) as [number, number];
    const when = new Date(y, mo - 1, d, h, mi);
    if (when.getTime() > now + FUTURE_TOLERANCE_MS) errors.time = 'Date et heure dans le futur';
    else observedAt = when.toISOString();
  }

  const lat = c.lat.trim() ? parseNumber(c.lat) : null;
  if (!c.lat.trim()) errors.lat = 'Latitude obligatoire';
  else if (lat === null || lat < -90 || lat > 90) errors.lat = 'Latitude invalide (−90 à 90)';
  const lon = c.lon.trim() ? parseNumber(c.lon) : null;
  if (!c.lon.trim()) errors.lon = 'Longitude obligatoire';
  else if (lon === null || lon < -180 || lon > 180) errors.lon = 'Longitude invalide (−180 à 180)';

  let species = 'unknown';
  if (c.species.trim()) {
    const code = resolveListValue('species', c.species, ref);
    if (code) species = code;
    else errors.species = listError('species', 'Espèce', c.species, ref);
  }
  let sex = 'unknown';
  if (c.sex.trim()) {
    const code = resolveListValue('sex', c.sex, ref);
    if (code) sex = code;
    else errors.sex = listError('sex', 'Sexe/âge', c.sex, ref);
  }
  let tag = 'undefined';
  if (c.tag_status.trim()) {
    const code = resolveListValue('tag_status', c.tag_status, ref);
    if (code) tag = code;
    else errors.tag_status = listError('tag_status', 'Marquage', c.tag_status, ref);
  }
  let breeding = 1;
  if (c.breeding_index.trim()) {
    const n = parseBreeding(c.breeding_index);
    if (n === null) errors.breeding_index = 'Indice : un chiffre de 0 à 9';
    else breeding = n;
  }
  let count = 1;
  if (c.count.trim()) {
    const n = parseNumber(c.count);
    if (n === null || !Number.isInteger(n) || n < 1 || n > 999) errors.count = 'Effectif : entier de 1 à 999';
    else count = n;
  }
  const wing = c.wing_tag_code.trim().toUpperCase();
  if (wing.length > 16) errors.wing_tag_code = 'Marque : 16 caractères au plus';
  if (c.notes.length > 2000) errors.notes = 'Notes : 2 000 caractères au plus';

  if (Object.keys(errors).length || !observedAt || lat === null || lon === null) return { errors, record: null };
  const stamp = new Date(now).toISOString();
  return {
    errors,
    record: {
      id: row.id,
      created_at: stamp,
      updated_at: stamp,
      deleted_at: null,
      observed_at: observedAt,
      lat: Math.round(lat * 1e5) / 1e5,
      lon: Math.round(lon * 1e5) / 1e5,
      location_source: 'map',
      gps_accuracy_m: null,
      species,
      sex,
      breeding_index: breeding,
      tag_status: tag,
      wing_tag_code: tag === 'read' && wing ? wing : null,
      ring_number: null,
      melanistic: false,
      count,
      notes: c.notes,
      nest_id: null,
    },
  };
}

export interface Fix {
  field: ListField;
  from: string;
  to: string;
  toLabel: string;
  rows: number;
}

export function proposeFixes(rows: SeriesRow[], ref: SeriesRef): Fix[] {
  const found = new Map<string, Fix>();
  for (const row of rows) {
    for (const field of LIST_FIELDS) {
      const raw = row.cells[field].trim();
      if (!raw || resolveListValue(field, raw, ref)) continue;
      const hint = suggestListValue(field, raw, ref);
      if (!hint) continue;
      const key = `${field}|${norm(raw)}`;
      const existing = found.get(key);
      if (existing) existing.rows++;
      else found.set(key, { field, from: raw, to: hint.code, toLabel: hint.label, rows: 1 });
    }
  }
  return [...found.values()];
}

export function applyFix(rows: SeriesRow[], fix: Fix): SeriesRow[] {
  const target = norm(fix.from);
  return rows.map((row) =>
    norm(row.cells[fix.field]) === target && row.cells[fix.field].trim()
      ? { ...row, cells: { ...row.cells, [fix.field]: fix.toLabel }, serverErrors: { ...row.serverErrors, [fix.field]: undefined } }
      : row,
  );
}

export interface Summary {
  total: number;
  valid: number;
  invalid: number;
  messages: string[];
}

export function summarize(rows: SeriesRow[], validations: Validation[]): Summary {
  let total = 0;
  let valid = 0;
  const messages: string[] = [];
  rows.forEach((row, i) => {
    if (isBlank(row)) return;
    total++;
    const v = validations[i]!;
    const server = Object.values(row.serverErrors).filter(Boolean);
    if (v.record && !server.length && !row.rowError) valid++;
    else {
      const list = [...Object.values(v.errors), ...server, ...(row.rowError ? [row.rowError] : [])];
      messages.push(`Ligne ${i + 1} : ${list.join(' ; ')}`);
    }
  });
  return { total, valid, invalid: total - valid, messages };
}

export function pluralize(n: number, one: string, many: string): string {
  return `${n} ${n > 1 ? many : one}`;
}

export interface BatchCreate {
  op: 'create';
  type: 'observation';
  id: string;
  changes: ObservationRecord;
}

export function buildOperations(records: ObservationRecord[]): BatchCreate[] {
  return records.map((r) => ({ op: 'create', type: 'observation', id: r.id, changes: r }));
}

export const BATCH_MAX = 200;

export function chunk<T>(items: T[], size = BATCH_MAX): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

export interface BatchResult {
  index: number;
  id: string;
  status: 'applied' | 'stale' | 'forbidden' | 'invalid' | 'not_found';
  error?: { code?: string; title?: string; detail?: string; errors?: { field: string; message: string }[] };
}

const SERVER_FIELD: Record<string, FieldKey> = {
  observed_at: 'date',
  lat: 'lat',
  lon: 'lon',
  species: 'species',
  sex: 'sex',
  breeding_index: 'breeding_index',
  tag_status: 'tag_status',
  wing_tag_code: 'wing_tag_code',
  count: 'count',
  notes: 'notes',
};

export function mapResult(result: BatchResult): { serverErrors: Partial<Record<FieldKey, string>>; rowError: string | null } {
  const serverErrors: Partial<Record<FieldKey, string>> = {};
  const loose: string[] = [];
  for (const e of result.error?.errors ?? []) {
    const key = SERVER_FIELD[e.field];
    if (key) serverErrors[key] = fieldMessage(e.message);
    else loose.push(fieldMessage(e.message));
  }
  if (result.error?.code === 'outside_territory') {
    loose.push(`${result.error.detail ?? 'Hors du territoire suivi'}. Corrigez la position de cette ligne, ou demandez à un administrateur d’étendre le territoire.`);
  }
  if (!Object.keys(serverErrors).length && !loose.length) {
    const fallback: Record<string, string> = {
      forbidden: 'Refusé : droits insuffisants.',
      not_found: 'Élément introuvable.',
      stale: 'Version plus récente sur le serveur.',
      invalid: 'Valeurs refusées par le serveur.',
    };
    loose.push(result.error?.detail ?? result.error?.title ?? fallback[result.status] ?? 'Refusé par le serveur.');
  }
  return { serverErrors, rowError: loose.length ? loose.join(' ; ') : null };
}

export function applyResults(rows: SeriesRow[], results: BatchResult[]): { rows: SeriesRow[]; created: number } {
  const byId = new Map(results.map((r) => [r.id, r]));
  let created = 0;
  const next: SeriesRow[] = [];
  for (const row of rows) {
    const r = byId.get(row.id);
    if (!r) next.push(row);
    else if (r.status === 'applied') created++;
    else next.push({ ...row, ...mapResult(r) });
  }
  return { rows: next, created };
}

export function rowsWithoutPosition(rows: SeriesRow[]): number[] {
  const out: number[] = [];
  rows.forEach((r, i) => {
    if (!isBlank(r) && !r.cells.lat.trim() && !r.cells.lon.trim()) out.push(i);
  });
  return out;
}

const TEMPLATE_HEADERS = ['Date', 'Heure', 'Latitude', 'Longitude', 'Espèce', 'Sexe/âge', 'Indice', 'Marquage', 'Marque', 'Effectif', 'Notes'];
const TEMPLATE_EXAMPLE = ['14/06/2026', '09:32', '48.68000', '5.89000', 'Busard cendré', 'Mâle', '5', 'Lu', 'R12', '1', 'Chasse au-dessus du colza'];

export function templateCsv(): string {
  return `\uFEFF${TEMPLATE_HEADERS.join(';')}\r\n${TEMPLATE_EXAMPLE.join(';')}\r\n`;
}
