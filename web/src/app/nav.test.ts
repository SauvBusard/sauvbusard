import { describe, expect, it } from 'vitest';
import type { Me } from '../lib/session/types';
import { buildNav, canSee, goTargets, requiredGrade } from './nav';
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
  r('/sql', 'user', 'analysis', { grade: 'data_manager' }),
  r('/admin/corbeille', 'admin', 'admin', { grade: 'data_manager' }),
  r('/regles', 'public', 'public'),
  r('/compte', 'user', 'footer', { allowWhenBlocked: true }),
];
const me = (role: Me['role']) => ({ id: 'u', role }) as Me;
const ctx = (m: Me | null, blocked = false) => ({ me: m, blocked, path: '/carte', href: (p: string) => p, counts: {} });

describe('grades', () => {
  const find = (path: string) => routes.find((x) => x.path === path)!;
  const visibleTo = (role: Me['role']) => routes.filter((x) => canSee(x, ctx(me(role)))).map((x) => x.path);

  it('defaults a member route to confirmed observer and an admin route to admin', () => {
    expect(requiredGrade(find('/carte'))).toBe('confirmed_observer');
    expect(requiredGrade(find('/admin'))).toBe('admin');
    expect(requiredGrade(find('/sql'))).toBe('data_manager');
    expect(requiredGrade(find('/admin/corbeille'))).toBe('data_manager');
  });

  it('shows each grade only what it can open', () => {
    expect(visibleTo('observer')).toEqual(['/analyse', '/regles']);
    expect(visibleTo('confirmed_observer')).toEqual(['/carte', '/analyse', '/corbeille', '/regles', '/compte']);
    expect(visibleTo('data_manager')).toEqual(['/carte', '/analyse', '/corbeille', '/sql', '/admin/corbeille', '/regles', '/compte']);
    expect(visibleTo('admin')).toEqual(routes.map((x) => x.path));
  });

  it('applies the same rule to the sidebar, the palette entries and the go-to keys', () => {
    const keys = (role: Me['role']) => [...goTargets(routes, ctx(me(role))).values()];
    expect(keys('confirmed_observer')).not.toContain('/sql');
    expect(keys('data_manager')).toContain('/sql');
    expect(keys('data_manager')).not.toContain('/admin');
    const manager = buildNav(routes, ctx(me('data_manager')));
    expect(manager.groups.find((g) => g.id === 'admin')!.items.map((i) => i.href)).toEqual(['/admin/corbeille']);
    expect(buildNav(routes, ctx(me('confirmed_observer'))).groups.some((g) => g.id === 'admin')).toBe(false);
  });
});

describe('sidebar navigation', () => {
  it('shows only public analysis and rules to visitors', () => {
    const nav = buildNav(routes, ctx(null));
    expect(nav.groups.map((g) => g.id)).toEqual(['analysis']);
    expect(nav.footer.map((i) => i.href)).toEqual(['/regles']);
  });

  it('adds the field group for users and the admin group for admins', () => {
    expect(buildNav(routes, ctx(me('confirmed_observer'))).groups.map((g) => g.id)).toEqual(['field', 'analysis']);
    expect(buildNav(routes, ctx(me('admin'))).groups.map((g) => g.id)).toEqual(['field', 'analysis', 'admin']);
  });

  it('hides workspace routes from blocked accounts but keeps the account pages', () => {
    const nav = buildNav(routes, ctx(me('confirmed_observer'), true));
    expect(nav.groups.map((g) => g.id)).toEqual(['analysis']);
    expect(nav.footer.map((i) => i.href)).toEqual(['/compte', '/regles']);
  });

  it('marks the active item and exposes go-to keys by role', () => {
    expect(buildNav(routes, ctx(me('confirmed_observer'))).groups[0]!.items[0]!.active).toBe(true);
    expect([...goTargets(routes, ctx(null)).keys()]).toEqual(['a', 'r']);
  });

  it('lists pinned views after the field group for signed-in users only', () => {
    const views = [{ id: 'v1', label: 'Mes marques', target: '/observations?marquage=read', icon }];
    const signedIn = buildNav(routes, { ...ctx(me('confirmed_observer')), views, search: '?marquage=read', path: '/observations' });
    expect(signedIn.groups.map((g) => g.id)).toEqual(['field', 'views', 'analysis']);
    expect(signedIn.groups[1]!.items[0]).toMatchObject({ label: 'Mes marques', testid: 'sidebar.view.v1', active: true });
    expect(buildNav(routes, { ...ctx(null), views }).groups.some((g) => g.id === 'views')).toBe(false);
  });

  it('collapses the analysis group by default on admin routes only', () => {
    const admin = buildNav(routes, { ...ctx(me('admin')), path: '/admin' });
    expect(admin.groups.find((g) => g.id === 'analysis')!.defaultCollapsed).toBe(true);
    expect(admin.groups.find((g) => g.id === 'admin')!.defaultCollapsed).toBe(false);
    expect(buildNav(routes, ctx(me('admin'))).groups.find((g) => g.id === 'analysis')!.defaultCollapsed).toBe(false);
  });

  it('gives the personal trash a neutral count', () => {
    const trash = r('/corbeille', 'user', 'footer', { nav: { group: 'footer', icon, order: 1, testid: 't', count: 'trash' } });
    const approvals = r('/admin/validations', 'admin', 'admin', { nav: { group: 'admin', icon, order: 1, testid: 'a', count: 'approvals' } });
    const nav = buildNav([trash, approvals], { ...ctx(me('admin')), counts: { trash: 3, approvals: 2 } });
    expect(nav.footer[0]).toMatchObject({ count: 3, tone: 'neutral' });
    expect(nav.groups[0]!.items[0]).toMatchObject({ count: 2, tone: undefined });
  });
});
