import type { Component } from 'svelte';
import { gradeAtLeast } from '../lib/session/grades';
import type { Me, Role } from '../lib/session/types';
import type { SidebarGroup, SidebarItem } from '../lib/ui/Sidebar.svelte';
import { SHELL } from './testids';
import type { NavCount, NavGroup, RouteDef } from './types';

const GROUPS: { id: NavGroup; label: string; testid?: string }[] = [
  { id: 'field', label: 'Terrain', testid: SHELL.sidebarGroup('field') },
  { id: 'analysis', label: 'Analyse', testid: SHELL.sidebarGroup('analysis') },
  { id: 'admin', label: 'Administration', testid: SHELL.sidebarGroup('admin') },
];

const COUNT_LABEL: Record<NavCount, (n: number) => string> = {
  approvals: (n) => `${n} compte${n > 1 ? 's' : ''} en attente`,
  reports: (n) => `${n} signalement${n > 1 ? 's' : ''} ouvert${n > 1 ? 's' : ''}`,
  trash: (n) => `${n} élément${n > 1 ? 's' : ''} dans la corbeille`,
};

export interface NavContext {
  me: Me | null;
  blocked: boolean;
  path: string;
  search?: string;
  href: (path: string) => string;
  counts: Partial<Record<NavCount, number | null>>;
  views?: PinnedView[];
}

export interface PinnedView {
  id: string;
  label: string;
  target: string;
  icon: Component;
}

export function requiredGrade(def: RouteDef): Role {
  return def.grade ?? (def.access === 'admin' ? 'admin' : 'confirmed_observer');
}

export function canSee(def: RouteDef, ctx: NavContext): boolean {
  if (def.redirect) return false;
  if (def.access === 'public') return true;
  if (!ctx.me) return false;
  if (ctx.blocked && !def.allowWhenBlocked) return false;
  if (def.allow && !def.allow(ctx.me)) return false;
  return gradeAtLeast(ctx.me, requiredGrade(def));
}

function isActive(def: RouteDef, path: string): boolean {
  if (def.path === path) return true;
  if (def.path === '/analyse' || def.path === '/admin') return false;
  return path.startsWith(`${def.path}/`);
}

function toItem(def: RouteDef, ctx: NavContext): SidebarItem {
  const nav = def.nav!;
  const count = nav.count ? (ctx.counts[nav.count] ?? null) : null;
  return {
    label: nav.label ?? (typeof def.title === 'string' ? def.title : def.path),
    href: ctx.href(def.path),
    icon: nav.icon,
    testid: nav.testid,
    active: isActive(def, ctx.path),
    count,
    countLabel: nav.count && count ? COUNT_LABEL[nav.count](count) : undefined,
    countTestid: nav.count ? SHELL.sidebarCount(nav.count) : undefined,
    shortcut: nav.goKey ? `g ${nav.goKey}` : undefined,
    tone: nav.count === 'trash' ? 'neutral' : undefined,
  };
}

export function buildNav(routes: RouteDef[], ctx: NavContext): { groups: SidebarGroup[]; footer: SidebarItem[] } {
  const visible = routes.filter((r) => r.nav && canSee(r, ctx));
  const byOrder = (a: RouteDef, b: RouteDef) => a.nav!.order - b.nav!.order;
  const groups: SidebarGroup[] = GROUPS.map((g) => ({
    id: g.id,
    label: g.label,
    testid: g.testid,
    defaultCollapsed: g.id === 'analysis' && ctx.path.startsWith('/admin'),
    items: visible.filter((r) => r.nav!.group === g.id).sort(byOrder).map((r) => toItem(r, ctx)),
  })).filter((g) => g.items.length);
  const views = ctx.me && !ctx.blocked ? (ctx.views ?? []) : [];
  if (views.length) {
    const at = groups.findIndex((g) => g.id === 'field') + 1;
    groups.splice(at, 0, {
      id: 'views',
      label: 'Vues épinglées',
      testid: undefined,
      items: views.map((v) => ({
        label: v.label,
        href: ctx.href(v.target),
        icon: v.icon,
        testid: SHELL.sidebarView(v.id),
        active: `${ctx.path}${ctx.search ?? ''}` === v.target,
      })),
    });
  }
  const footer = visible
    .filter((r) => r.nav!.group === 'footer' || r.nav!.group === 'public')
    .sort((a, b) => (a.nav!.group === b.nav!.group ? byOrder(a, b) : a.nav!.group === 'footer' ? -1 : 1))
    .map((r) => toItem(r, ctx));
  return { groups, footer };
}

export function goTargets(routes: RouteDef[], ctx: NavContext): Map<string, string> {
  const map = new Map<string, string>();
  for (const r of routes) if (r.nav?.goKey && canSee(r, ctx)) map.set(r.nav.goKey, r.path);
  return map;
}
