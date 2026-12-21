export type HistoryMode = 'push' | 'replace';

export function readParams(): URLSearchParams {
  return new URLSearchParams(window.location.search);
}

export function getParam(key: string): string | null {
  return readParams().get(key);
}

export function canonicalSearch(params: URLSearchParams): string {
  const entries = [...params.entries()].filter(([, v]) => v !== '').sort(([a], [b]) => a.localeCompare(b));
  const text = new URLSearchParams(entries).toString();
  return text ? `?${text}` : '';
}

export function setParams(changes: Record<string, string | null | undefined>, mode: HistoryMode = 'push'): void {
  const params = readParams();
  for (const [key, value] of Object.entries(changes)) {
    if (value === null || value === undefined || value === '') params.delete(key);
    else params.set(key, value);
  }
  const next = `${window.location.pathname}${canonicalSearch(params)}${window.location.hash}`;
  if (next === `${window.location.pathname}${window.location.search}${window.location.hash}`) return;
  const state = window.history.state;
  if (mode === 'push') window.history.pushState(state, '', next);
  else window.history.replaceState(state, '', next);
  window.dispatchEvent(new CustomEvent('sb:urlchange'));
}
