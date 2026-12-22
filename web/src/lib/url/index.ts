import { UrlWriter, canonicalSearch as canonical, type Changes, type HistoryHost, type HistoryMode } from './core';

export * from './core';

const windowHost: HistoryHost = {
  location: () => ({ pathname: window.location.pathname, search: window.location.search, hash: window.location.hash }),
  push: (url) => window.history.pushState(window.history.state, '', url),
  replace: (url) => window.history.replaceState(window.history.state, '', url),
  emit: () => window.dispatchEvent(new CustomEvent('sb:urlchange')),
  now: () => Date.now(),
};

const writer = new UrlWriter(windowHost);

export function readParams(): URLSearchParams {
  return new URLSearchParams(window.location.search);
}

export function getParam(key: string): string | null {
  return readParams().get(key);
}

export function canonicalSearch(params: URLSearchParams, defaults?: Record<string, string>): string {
  return canonical(params, { defaults });
}

export function setParams(changes: Changes, mode: HistoryMode = 'push', defaults?: Record<string, string>): void {
  writer.set(changes, mode, defaults);
}

export function normalizeUrl(): void {
  writer.normalize();
}
