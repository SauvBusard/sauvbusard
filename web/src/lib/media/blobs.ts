import { config } from '../../app/config';
import { ApiError } from '../api';
import { authorizedFetch } from '../session/index.svelte';
import { readProblem } from '../session/problem';

export function absoluteMediaUrl(path: string): string {
  if (/^https?:\/\//.test(path)) return path;
  const origin = /^https?:\/\//.test(config.apiUrl) ? new URL(config.apiUrl).origin : window.location.origin;
  return new URL(path, origin).toString();
}

const MAX_CONCURRENT = 6;
let running = 0;
const waiting: (() => void)[] = [];

async function slot<T>(task: () => Promise<T>): Promise<T> {
  if (running >= MAX_CONCURRENT) await new Promise<void>((resolve) => waiting.push(resolve));
  running++;
  try {
    return await task();
  } finally {
    running--;
    waiting.shift()?.();
  }
}

interface Entry {
  url: Promise<string>;
  refs: number;
}

const cache = new Map<string, Entry>();

async function download(path: string, signal?: AbortSignal): Promise<string> {
  return slot(async () => {
    if (signal?.aborted) throw new DOMException('aborted', 'AbortError');
    const response = await authorizedFetch(absoluteMediaUrl(path), { signal });
    if (!response.ok) throw new ApiError(response.status, await readProblem(response));
    return URL.createObjectURL(await response.blob());
  });
}

export function acquireBlob(path: string): { url: Promise<string>; release: () => void } {
  let entry = cache.get(path);
  if (!entry) {
    entry = { url: download(path), refs: 0 };
    const created = entry;
    entry.url.catch(() => {
      if (cache.get(path) === created) cache.delete(path);
    });
    cache.set(path, entry);
  }
  entry.refs++;
  const held = entry;
  let released = false;
  return {
    url: entry.url,
    release() {
      if (released) return;
      released = true;
      held.refs--;
      if (held.refs > 0) return;
      if (cache.get(path) === held) cache.delete(path);
      void held.url.then((u) => URL.revokeObjectURL(u)).catch(() => {});
    },
  };
}

export async function fetchBlob(path: string, signal?: AbortSignal): Promise<Blob> {
  const response = await authorizedFetch(absoluteMediaUrl(path), { signal });
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  return response.blob();
}
