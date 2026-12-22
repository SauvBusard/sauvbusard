import { api } from '../api';
import { canonicalSearch, readParams, setParams } from '../url';

export type ViewKind = 'map' | 'observations' | 'nests';

export interface SavedView {
  id: string;
  kind: string;
  name: string;
  state: string;
  pinned: boolean;
  created_at: string;
  updated_at: string;
}

export interface ViewEntry {
  id: string;
  kind: ViewKind;
  name: string;
  state: string;
  pinned: boolean;
  builtin: boolean;
}

export const VIEW_PARAMS = [
  'esp', 'du', 'au', 'annee', 'statut', 'indice', 'dep', 'reg', 'secteur', 'culture', 'protection', 'accord', 'marque', 'marquage', 'sexe', 'auteur', 'mes', 'medias', 'q', 'tri', 'cols', 'partage',
] as const;

export const MAX_STATE = 4096;

export const savedViews = $state<{ items: SavedView[]; status: 'idle' | 'loading' | 'ready' | 'error' }>({ items: [], status: 'idle' });

export const DEFAULT_VIEWS: ViewEntry[] = [
  { id: 'default:mes-donnees', kind: 'observations', name: 'Mes données', state: 'mes=1', pinned: false, builtin: true },
  { id: 'default:nids-a-proteger', kind: 'nests', name: 'Nids à protéger', state: 'statut=located%2Cmarked', pinned: false, builtin: true },
  { id: 'default:envols-de-la-saison', kind: 'nests', name: 'Envols de la saison', state: 'statut=fledged%2Cfledged_cleared', pinned: false, builtin: true },
  { id: 'default:observations-avec-marque', kind: 'observations', name: 'Observations avec marque', state: 'marquage=read', pinned: false, builtin: true },
];

export function viewState(params: URLSearchParams): string {
  const kept = new URLSearchParams();
  for (const key of VIEW_PARAMS) {
    const value = params.get(key);
    if (value) kept.set(key, value);
  }
  return normalizeState(kept.toString());
}

export function normalizeState(state: string): string {
  const input = new URLSearchParams(state.startsWith('?') ? state.slice(1) : state);
  const kept = new URLSearchParams();
  for (const key of VIEW_PARAMS) {
    const value = input.get(key);
    if (value) kept.set(key, value);
  }
  return canonicalSearch(kept).replace(/^\?/, '');
}

export function applyViewState(state: string): void {
  const target = new URLSearchParams(state);
  const changes: Record<string, string | null> = {};
  for (const key of VIEW_PARAMS) changes[key] = target.get(key);
  setParams(changes, 'push');
}

export function currentViewState(): string {
  return viewState(readParams());
}

export function sameState(a: string, b: string): boolean {
  return normalizeState(a) === normalizeState(b);
}

const PATHS: Record<string, string> = { observations: '/observations', nests: '/nids', map: '/carte' };

export function viewPath(kind: string): string {
  return PATHS[kind] ?? '/carte';
}

export function viewHref(view: { kind: string; state: string }): string {
  const state = normalizeState(view.state);
  return `${viewPath(view.kind)}${state ? `?${state}` : ''}`;
}

export function toEntry(view: SavedView): ViewEntry {
  return { id: view.id, kind: view.kind as ViewKind, name: view.name, state: view.state, pinned: view.pinned, builtin: false };
}

export function viewsFor(kind: ViewKind, stored: SavedView[] = savedViews.items): ViewEntry[] {
  const defaults = DEFAULT_VIEWS.filter((v) => v.kind === kind);
  return [...defaults, ...stored.filter((v) => v.kind === kind).map(toEntry)];
}

export function matchingView(entries: ViewEntry[], state: string): ViewEntry | null {
  return entries.find((e) => sameState(e.state, state)) ?? null;
}

export async function loadViews(kind?: ViewKind): Promise<void> {
  savedViews.status = 'loading';
  try {
    const items = await api<SavedView[]>('/me/views', { query: { kind } });
    if (kind) savedViews.items = [...savedViews.items.filter((v) => v.kind !== kind), ...items];
    else savedViews.items = items;
    savedViews.status = 'ready';
  } catch {
    savedViews.status = 'error';
  }
}

export async function saveView(input: { kind: ViewKind; name: string; state: string; pinned: boolean }): Promise<SavedView> {
  const created = await api<SavedView>('/me/views', { method: 'POST', body: { ...input, state: normalizeState(input.state) } });
  savedViews.items = [created, ...savedViews.items];
  return created;
}

export async function updateView(id: string, input: { kind: ViewKind; name: string; state: string; pinned: boolean }): Promise<SavedView> {
  const updated = await api<SavedView>(`/me/views/${id}`, { method: 'PUT', body: input });
  savedViews.items = savedViews.items.map((v) => (v.id === id ? updated : v));
  return updated;
}

export async function deleteView(id: string): Promise<void> {
  await api(`/me/views/${id}`, { method: 'DELETE' });
  savedViews.items = savedViews.items.filter((v) => v.id !== id);
}

export function pinnedViews(): SavedView[] {
  return savedViews.items.filter((v) => v.pinned);
}
