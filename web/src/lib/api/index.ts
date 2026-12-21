import { config } from '../../app/config';
import { authorizedFetch } from '../session/index.svelte';
import { ApiError, readProblem } from '../session/problem';

export { ApiError } from '../session/problem';
export type { Problem } from '../session/types';

export type Query = Record<string, string | number | boolean | null | undefined | string[]>;

export interface ApiInit {
  method?: 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';
  query?: Query;
  body?: unknown;
  ifMatch?: string;
  signal?: AbortSignal;
}

export function apiUrl(path: string, query?: Query): string {
  const url = new URL(`${config.apiUrl}${path}`, window.location.origin);
  for (const [key, value] of Object.entries(query ?? {})) {
    if (value === null || value === undefined || value === '') continue;
    url.searchParams.set(key, Array.isArray(value) ? value.join(',') : String(value));
  }
  return url.toString();
}

export async function api<T>(path: string, init: ApiInit = {}): Promise<T> {
  const headers: Record<string, string> = { Accept: 'application/json' };
  if (init.body !== undefined) headers['Content-Type'] = 'application/json';
  if (init.ifMatch) headers['If-Match'] = `"${init.ifMatch}"`;
  let response: Response;
  try {
    response = await authorizedFetch(apiUrl(path, init.query), {
      method: init.method ?? 'GET',
      headers,
      body: init.body === undefined ? undefined : JSON.stringify(init.body),
      signal: init.signal,
    });
  } catch (e) {
    if (e instanceof DOMException && e.name === 'AbortError') throw e;
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  if (response.status === 204) return undefined as T;
  return (await response.json()) as T;
}

export interface SearchHit {
  kind: 'observation' | 'nest' | 'user' | 'sector';
  id: string;
  label: string;
  sublabel: string | null;
}

export function search(q: string, signal?: AbortSignal): Promise<{ items: SearchHit[] }> {
  return api('/search', { query: { q, limit: 10 }, signal });
}
