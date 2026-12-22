export interface HistoryEntry {
  sql: string;
  at: string;
  ms: number;
  rows: number;
}

export const HISTORY_KEY = 'sb.sql.history';
export const HISTORY_MAX = 50;

export function pushHistory(list: HistoryEntry[], entry: HistoryEntry): HistoryEntry[] {
  const key = entry.sql.trim();
  return [entry, ...list.filter((e) => e.sql.trim() !== key)].slice(0, HISTORY_MAX);
}

function readJson<T>(key: string): T[] {
  try {
    const raw = localStorage.getItem(key);
    const parsed: unknown = raw ? JSON.parse(raw) : [];
    return Array.isArray(parsed) ? (parsed as T[]) : [];
  } catch {
    return [];
  }
}

function writeJson(key: string, value: unknown): void {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch {
    return;
  }
}

export function loadHistory(): HistoryEntry[] {
  return readJson<HistoryEntry>(HISTORY_KEY).filter((e) => typeof e?.sql === 'string').slice(0, HISTORY_MAX);
}

export function saveHistory(list: HistoryEntry[]): void {
  writeJson(HISTORY_KEY, list);
}

export interface SavedQuery {
  id: string;
  name: string;
  sql: string;
  local: boolean;
}

export const SAVED_KEY = 'sb.sql.saved';

export function loadLocalSaved(): SavedQuery[] {
  return readJson<{ id: string; name: string; sql: string }>(SAVED_KEY)
    .filter((e) => typeof e?.sql === 'string' && typeof e?.name === 'string')
    .map((e) => ({ ...e, local: true }));
}

export function saveLocalSaved(list: SavedQuery[]): void {
  writeJson(
    SAVED_KEY,
    list.map(({ id, name, sql }) => ({ id, name, sql })),
  );
}

export function uuidv7(now = Date.now(), random: (n: number) => Uint8Array = (n) => crypto.getRandomValues(new Uint8Array(n))): string {
  const bytes = random(16);
  const ts = BigInt(now);
  for (let i = 0; i < 6; i++) bytes[i] = Number((ts >> BigInt(8 * (5 - i))) & 0xffn);
  bytes[6] = (bytes[6]! & 0x0f) | 0x70;
  bytes[8] = (bytes[8]! & 0x3f) | 0x80;
  const hex = [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

export function withoutSaved(list: SavedQuery[], id: string): SavedQuery[] {
  return list.filter((q) => q.id !== id);
}

export function withSaved(list: SavedQuery[], query: SavedQuery): SavedQuery[] {
  return list.some((q) => q.id === query.id) ? list : [query, ...list];
}
