import LayoutDashboardIcon from '@lucide/svelte/icons/layout-dashboard';
import ChartLineIcon from '@lucide/svelte/icons/chart-line';
import BadgeCheckIcon from '@lucide/svelte/icons/badge-check';
import FootprintsIcon from '@lucide/svelte/icons/footprints';
import GitCompareIcon from '@lucide/svelte/icons/git-compare';
import TagIcon from '@lucide/svelte/icons/tag';
import ListChecksIcon from '@lucide/svelte/icons/list-checks';
import SparklesIcon from '@lucide/svelte/icons/sparkles';
import type { RouteDef } from '../../app/types';
import { registerParam } from '../../lib/url/core';
import { TID as AI_TID } from './ai/testids';
import { TID } from './testids';

registerParam('x', { kind: 'text', max: 120 });
registerParam('comparer', { kind: 'flag' });

export const routes: RouteDef[] = [
  {
    path: '/analyse',
    load: () => import('./DashboardPage.svelte'),
    title: 'Tableau de bord',
    crumbs: [{ label: 'Analyse' }, { label: 'Tableau de bord' }],
    access: 'user',
    snapshot: true,
    nav: { group: 'analysis', icon: LayoutDashboardIcon, order: 10, testid: TID.nav.analysis, goKey: 'a' },
  },
  {
    path: '/analyse/phenologie',
    load: () => import('./PhenologyPage.svelte'),
    title: 'Phénologie',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Phénologie' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: ChartLineIcon, order: 20, testid: TID.nav.phenology },
  },
  {
    path: '/analyse/reproduction',
    load: () => import('./ReproductionPage.svelte'),
    title: 'Reproduction',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Reproduction' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: BadgeCheckIcon, order: 30, testid: TID.nav.reproduction },
  },
  {
    path: '/analyse/effort',
    load: () => import('./EffortPage.svelte'),
    title: 'Effort',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Effort' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: FootprintsIcon, order: 40, label: "Analyse de l’effort", testid: TID.nav.effort },
  },
  {
    path: '/analyse/comparaison',
    load: () => import('./ComparePage.svelte'),
    title: 'Comparaison',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Comparaison' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: GitCompareIcon, order: 50, testid: TID.nav.compare },
  },
  {
    path: '/analyse/marques',
    load: () => import('./TagsPage.svelte'),
    title: 'Marques',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Marques' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: TagIcon, order: 60, testid: TID.nav.tags },
  },
  {
    path: '/analyse/qualite',
    load: () => import('./QualityPage.svelte'),
    title: 'Qualité',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Qualité' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: ListChecksIcon, order: 70, testid: TID.nav.quality },
  },
  {
    path: '/analyse/aide-ia',
    load: () => import('./ai/AiGuidePage.svelte'),
    title: 'Aide IA',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Aide IA' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: SparklesIcon, order: 85, testid: AI_TID.nav, goKey: 'i' },
  },
  { path: '/phenologie', load: () => import('./DashboardPage.svelte'), title: '', crumbs: [], access: 'public', redirect: '/analyse/phenologie' },
  { path: '/marques', load: () => import('./DashboardPage.svelte'), title: '', crumbs: [], access: 'public', redirect: '/analyse/marques' },
];
