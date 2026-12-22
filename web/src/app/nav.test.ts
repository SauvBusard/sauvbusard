import { describe, expect, it } from 'vitest';
import type { Me } from '../lib/session/types';
import { buildNav, goTargets } from './nav';
import type { RouteDef } from './types';

const icon = (() => null) as never;
const load = () => Promise.resolve({ default: icon });
const r = (path: string, access: RouteDef['access'], group: 'field' | 'analysis' | 'admin' | 'footer' | 'public', extra: Partial<RouteDef> = {}): RouteDef => ({
  path,
  load,
  title: path,
  crumbs: [],
  access,
  nav: { group, icon, order: 1, testid: `t${path}`, goKey: path[1] },
  ...extra,
});
const routes = [
  r('/carte', 'user', 'field'),
  r('/analyse', 'public', 'analysis'),
  r('/admin', 'admin', 'admin'),
  r('/corbeille', 'user', 'footer'),
  r('/regles', 'public', 'public'),
  r('/compte', 'user', 'footer', { allowWhenBlocked: true }),
];
const me = (role: Me['role']) => ({ id: 'u', role }) as Me;
const ctx = (m: Me | null, blocked = false) => ({ me: m, blocked, path: '/carte', href: (p: string) => p, counts: {} });

describe('sidebar navigation', () => {
  it('shows only public analysis and rules to visitors', () => {
    const nav = buildNav(routes, ctx(null));
    expect(nav.groups.map((g) => g.id)).toEqual(['analysis']);
    expect(nav.footer.map((i) => i.href)).toEqual(['/regles']);
  });

  it('adds the field group for users and the admin group for admins', () => {
    expect(buildNav(routes, ctx(me('observer'))).groups.map((g) => g.id)).toEqual(['field', 'analysis']);
    expect(buildNav(routes, ctx(me('admin'))).groups.map((g) => g.id)).toEqual(['field', 'analysis', 'admin']);
  });

  it('hides workspace routes from blocked accounts but keeps the account pages', () => {
    const nav = buildNav(routes, ctx(me('observer'), true));
    expect(nav.groups.map((g) => g.id)).toEqual(['analysis']);
    expect(nav.footer.map((i) => i.href)).toEqual(['/compte', '/regles']);
  });

  it('marks the active item and exposes go-to keys by role', () => {
    expect(buildNav(routes, ctx(me('observer'))).groups[0]!.items[0]!.active).toBe(true);
    expect([...goTargets(routes, ctx(null)).keys()]).toEqual(['a', 'r']);
  });

  it('lists pinned views after the field group for signed-in users only', () => {
    const views = [{ id: 'v1', label: 'Mes marques', target: '/observations?marquage=read', icon }];
    const signedIn = buildNav(routes, { ...ctx(me('observer')), views, search: '?marquage=read', path: '/observations' });
    expect(signedIn.groups.map((g) => g.id)).toEqual(['field', 'views', 'analysis']);
    expect(signedIn.groups[1]!.items[0]).toMatchObject({ label: 'Mes marques', testid: 'sidebar.view.v1', active: true });
    expect(buildNav(routes, { ...ctx(null), views }).groups.some((g) => g.id === 'views')).toBe(false);
  });
});
