export const PRACTICE_CODE = 'practice_mode';

const READS = new Set(['GET', 'HEAD', 'OPTIONS']);

export function apiPath(url: string, apiBase: string, origin: string): string | null {
  let target: URL;
  let base: URL;
  try {
    target = new URL(url, origin);
    base = new URL(apiBase.replace(/\/$/, ''), origin);
  } catch {
    return null;
  }
  if (target.origin !== base.origin || !target.pathname.startsWith(`${base.pathname}/`)) return null;
  return target.pathname.slice(base.pathname.length);
}

export function isWrite(method: string | undefined): boolean {
  return !READS.has((method ?? 'GET').toUpperCase());
}

export function blocks(method: string | undefined, path: string | null): boolean {
  return path !== null && isWrite(method) && !path.startsWith('/auth/');
}

export function createdRecord(method: string | undefined, path: string | null, status: number): boolean {
  return (method ?? 'GET').toUpperCase() === 'POST' && status >= 200 && status < 300 && (path === '/observations' || path === '/nests');
}

export interface NetHooks {
  practice: () => boolean;
  onCreated: () => void;
}

function describe(input: RequestInfo | URL, init?: RequestInit): { url: string; method: string } {
  if (input instanceof Request) return { url: input.url, method: init?.method ?? input.method };
  return { url: String(input), method: init?.method ?? 'GET' };
}

export function installNet(apiBase: string, hooks: NetHooks): () => void {
  const original = window.fetch;
  const wrapped: typeof fetch = async (input, init) => {
    const { url, method } = describe(input, init);
    const path = apiPath(url, apiBase, window.location.origin);
    if (hooks.practice() && blocks(method, path)) {
      const body = JSON.stringify({ type: 'about:blank', title: 'Mode entraînement', status: 409, code: PRACTICE_CODE, detail: 'Exercice : rien n’est envoyé.' });
      return new Response(body, { status: 409, headers: { 'Content-Type': 'application/problem+json' } });
    }
    const response = await original.call(window, input, init);
    if (createdRecord(method, path, response.status)) hooks.onCreated();
    return response;
  };
  window.fetch = wrapped;
  return () => {
    if (window.fetch === wrapped) window.fetch = original;
  };
}
