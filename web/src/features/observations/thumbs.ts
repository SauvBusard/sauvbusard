import { config } from '../../app/config';
import { authorizedFetch } from '../../lib/session/index.svelte';

const LIMIT = 6;
let active = 0;
const waiting: (() => void)[] = [];

function slot(): Promise<void> {
  if (active < LIMIT) {
    active += 1;
    return Promise.resolve();
  }
  return new Promise((resolve) => waiting.push(() => resolve()));
}

function release(): void {
  const next = waiting.shift();
  if (next) next();
  else active -= 1;
}

export function mediaUrl(path: string): string {
  if (/^https?:/.test(path)) return path;
  const origin = /^https?:/.test(config.apiUrl) ? new URL(config.apiUrl).origin : window.location.origin;
  return new URL(path, origin).toString();
}

export async function loadBlobUrl(path: string, signal: AbortSignal): Promise<string> {
  await slot();
  try {
    if (signal.aborted) throw new DOMException('aborted', 'AbortError');
    const response = await authorizedFetch(mediaUrl(path), { signal });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return URL.createObjectURL(await response.blob());
  } finally {
    release();
  }
}
