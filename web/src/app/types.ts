import type { Component } from 'svelte';
import type { Me, Role } from '../lib/session/types';

export type Access = 'public' | 'user' | 'admin';

export type NavGroup = 'field' | 'analysis' | 'admin' | 'footer' | 'public';

export type NavCount = 'approvals' | 'reports' | 'feedback' | 'trash';

export type RouteParams = Record<string, string>;

export interface Crumb {
  label: string;
  path?: string;
}

export interface NavEntry {
  group: NavGroup;
  icon: Component;
  order: number;
  label?: string;
  testid: string;
  count?: NavCount;
  goKey?: string;
}

export type PageModule = { default: Component<{ params: RouteParams }> } | { default: Component };

export interface RouteDef {
  path: string;
  load: () => Promise<PageModule>;
  title: string | ((params: RouteParams) => string);
  crumbs: Crumb[] | ((params: RouteParams) => Crumb[]);
  access: Access;
  grade?: Role;
  allow?: (me: Me) => boolean;
  nav?: NavEntry;
  layout?: 'shell' | 'bare' | 'home';
  allowWhenBlocked?: boolean;
  narrowOk?: boolean;
  flush?: boolean;
  snapshot?: boolean;
  redirect?: string | ((params: RouteParams, search: URLSearchParams) => string);
}

export type PanelKind = 'observation' | 'nest' | 'user' | 'media';

export interface PanelTarget {
  kind: PanelKind;
  id: string;
}

export interface PanelDef {
  kind: PanelKind;
  load: () => Promise<{ default: Component<{ id: string }> }>;
}
