import { similarityKey } from './sanitize';

export const LOG_CAPACITY = 300;

const lines: string[] = [];

function stamp(at: Date): string {
  const p = (n: number, w = 2) => String(n).padStart(w, '0');
  return `${p(at.getHours())}:${p(at.getMinutes())}:${p(at.getSeconds())}.${p(at.getMilliseconds(), 3)}`;
}

let lastKey = '';
let repeats = 1;

export function log(level: 'I' | 'W' | 'E', message: string, at = new Date()): void {
  const body = `${level} ${message.replace(/[\r\n]+/g, ' ')}`;
  const key = similarityKey(body);
  const previous = lines[lines.length - 1];
  if (previous !== undefined && key === lastKey) {
    repeats += 1;
    lines[lines.length - 1] = `${previous.replace(/ \(×\d+\)$/, '')} (×${repeats})`;
    return;
  }
  lastKey = key;
  repeats = 1;
  lines.push(`${stamp(at)} ${body}`);
  if (lines.length > LOG_CAPACITY) lines.splice(0, lines.length - LOG_CAPACITY);
}

export function logText(): string {
  return lines.join('\n');
}

export function clearLog(): void {
  lines.length = 0;
  lastKey = '';
  repeats = 1;
}

function routeOf(input: string): string {
  try {
    return new URL(input, 'http://x.invalid').pathname;
  } catch {
    return input.split('?')[0] ?? '';
  }
}

export function logRequest(method: string, input: string, status: number, durationMs: number): void {
  const level = status === 0 || status >= 500 ? 'E' : status >= 400 ? 'W' : 'I';
  log(level, `${method.toUpperCase()} ${routeOf(input)} ${status || 'réseau'} ${Math.round(durationMs)} ms`);
}

type Fetcher = (input: RequestInfo | URL, init?: RequestInit) => Promise<Response>;

export function loggedFetch(fetcher: Fetcher): Fetcher {
  return async (input, init) => {
    const started = performance.now();
    const url = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
    const method = init?.method ?? (typeof input === 'object' && 'method' in input ? input.method : 'GET');
    try {
      const response = await fetcher(input, init);
      logRequest(method, url, response.status, performance.now() - started);
      return response;
    } catch (e) {
      if (!(e instanceof DOMException && e.name === 'AbortError')) logRequest(method, url, 0, performance.now() - started);
      throw e;
    }
  };
}

let installed = false;

export function installLogCapture(target: Window = window): void {
  if (installed) return;
  installed = true;
  target.addEventListener('error', (event) => log('E', `erreur ${event.message || 'inconnue'}`));
  target.addEventListener('unhandledrejection', (event) => {
    const reason = event.reason instanceof Error ? `${event.reason.name}: ${event.reason.message}` : String(event.reason);
    log('E', `promesse rejetée ${reason}`);
  });
  for (const level of ['warn', 'error'] as const) {
    const original = console[level].bind(console);
    console[level] = (...args: unknown[]) => {
      log(level === 'warn' ? 'W' : 'E', `console ${args.map((a) => (a instanceof Error ? `${a.name}: ${a.message}` : typeof a === 'string' ? a : '[objet]')).join(' ')}`);
      original(...args);
    };
  }
}
