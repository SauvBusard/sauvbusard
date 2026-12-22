import type { RouteDef, RouteParams } from './types';

export interface Compiled {
  def: RouteDef;
  segments: string[];
  score: number;
}

export interface Match {
  def: RouteDef;
  params: RouteParams;
}

export function normalizePath(pathname: string, base: string): string {
  const prefix = base.replace(/\/$/, '');
  let path = prefix && pathname.startsWith(prefix) ? pathname.slice(prefix.length) : pathname;
  path = path.replace(/\/+$/, '');
  return path || '/';
}

export function compile(routes: RouteDef[]): Compiled[] {
  return routes
    .map((def) => {
      const segments = def.path.split('/').filter(Boolean);
      const score = segments.reduce((s, seg) => s * 3 + (seg.startsWith(':') ? 1 : 2), 1);
      return { def, segments, score };
    })
    .sort((a, b) => b.segments.length - a.segments.length || b.score - a.score);
}

export function matchPath(compiled: Compiled[], path: string): Match | null {
  const parts = path.split('/').filter(Boolean);
  for (const c of compiled) {
    if (c.segments.length !== parts.length) continue;
    const params: RouteParams = {};
    let ok = true;
    for (let i = 0; i < parts.length; i++) {
      const seg = c.segments[i]!;
      const part = decodeURIComponent(parts[i]!);
      if (seg.startsWith(':')) params[seg.slice(1)] = part;
      else if (seg !== part) {
        ok = false;
        break;
      }
    }
    if (ok) return { def: c.def, params };
  }
  return null;
}

export function safeNext(value: string | null): string {
  const fallback = '/carte';
  if (!value || !value.startsWith('/') || /[\\\u0000-\u001f\u007f]/.test(value)) return fallback;
  try {
    const origin = 'https://sb.invalid';
    const url = new URL(value, origin);
    if (url.origin !== origin || url.pathname.startsWith('//')) return fallback;
  } catch {
    return fallback;
  }
  return value;
}

export function documentTitle(title: string, crumbs: { label: string }[]): string {
  const parts = [title, ...crumbs.slice(0, -1).reverse().map((c) => c.label)].filter(Boolean);
  return [...new Set(parts), 'SauvBusard'].join(' · ');
}
