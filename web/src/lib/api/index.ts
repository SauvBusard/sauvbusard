import { config } from '../../app/config';
import { authorizedFetch } from '../session/index.svelte';
import { ApiError, readProblem } from '../session/problem';
import type { BodyOf, MethodsOf, PathParams, QueryOf, ResponseOf, Schema, paths } from './types';

export { ApiError } from '../session/problem';
export type { Problem } from '../session/types';
export type * from './types';

export type Query = Record<string, string | number | boolean | null | undefined | string[]>;

export interface ApiInit {
  method?: 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';
  query?: Query;
  body?: unknown;
  ifMatch?: string;
  signal?: AbortSignal;
}

export interface ApiResponse<T> {
  data: T;
  etag: string | null;
  status: number;
}

export function apiUrl(path: string, query?: Query): string {
  const url = new URL(`${config.apiUrl}${path}`, window.location.origin);
  const entries = Object.entries(query ?? {}).sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  for (const [key, value] of entries) {
    if (value === null || value === undefined || value === '') continue;
    url.searchParams.set(key, Array.isArray(value) ? value.join(',') : String(value));
  }
  return url.toString();
}

export function quoteEtag(version: string): string {
  return /^(W\/)?".*"$/.test(version) ? version : `"${version}"`;
}

export function unquoteEtag(etag: string | null): string | null {
  if (!etag) return null;
  return etag.replace(/^W\//, '').replace(/^"(.*)"$/, '$1');
}

export function etagOf(record: { updated_at?: string | null } | null | undefined): string | undefined {
  return record?.updated_at ?? undefined;
}

export async function apiResponse<T>(path: string, init: ApiInit = {}): Promise<ApiResponse<T>> {
  const headers: Record<string, string> = { Accept: 'application/json' };
  if (init.body !== undefined) headers['Content-Type'] = 'application/json';
  if (init.ifMatch) headers['If-Match'] = quoteEtag(init.ifMatch);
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
  const etag = unquoteEtag(response.headers.get('ETag'));
  if (response.status === 204) return { data: undefined as T, etag, status: 204 };
  return { data: (await response.json()) as T, etag, status: response.status };
}

export async function api<T>(path: string, init: ApiInit = {}): Promise<T> {
  return (await apiResponse<T>(path, init)).data;
}

export function fillPath(template: string, params: PathParams = {}): string {
  return template.replace(/\{(\w+)\}/g, (_, name: string) => {
    const value = params[name];
    if (value === undefined) throw new Error(`Paramètre de chemin manquant : ${name}`);
    return encodeURIComponent(String(value));
  });
}

export interface TypedInit<P extends keyof paths, M extends 'get' | 'post' | 'put' | 'patch' | 'delete'> {
  path?: PathParams;
  query?: QueryOf<P, M>;
  body?: BodyOf<P, M>;
  ifMatch?: string;
  signal?: AbortSignal;
}

export function request<P extends keyof paths, M extends MethodsOf<P>>(
  method: M,
  path: P,
  init: TypedInit<P, M> = {},
): Promise<ResponseOf<P, M>> {
  return api(fillPath(path as string, init.path), {
    method: String(method).toUpperCase() as ApiInit['method'],
    query: init.query as Query | undefined,
    body: init.body,
    ifMatch: init.ifMatch,
    signal: init.signal,
  });
}

export function isStale(error: unknown): error is ApiError {
  return error instanceof ApiError && error.status === 412;
}

export function serverRecordOf(error: unknown): Record<string, unknown> | null {
  return error instanceof ApiError ? ((error.problem?.server_record as Record<string, unknown> | undefined) ?? null) : null;
}

export type SearchHit = Schema<'SearchResult'>['items'][number];

export function search(q: string, signal?: AbortSignal): Promise<{ items: SearchHit[] }> {
  return api('/search', { query: { q, limit: 10 }, signal });
}
