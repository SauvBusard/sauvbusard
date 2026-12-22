import ScaleIcon from '@lucide/svelte/icons/scale';
import type { RouteDef } from '../../app/types';

export const routes: RouteDef[] = [
  {
    path: '/',
    load: () => import('./HomePage.svelte'),
    title: 'Protection des busards',
    crumbs: [],
    access: 'public',
    layout: 'home',
    narrowOk: true,
  },
  {
    path: '/regles',
    load: () => import('./RulesPage.svelte'),
    title: 'Règles de la communauté',
    crumbs: [{ label: 'Règles de la communauté' }],
    access: 'public',
    narrowOk: true,
    nav: { group: 'public', icon: ScaleIcon, order: 10, label: 'Règles', testid: 'sidebar.item.rules' },
  },
  { path: '/rules', load: () => import('./RulesPage.svelte'), title: '', crumbs: [], access: 'public', redirect: '/regles' },
  {
    path: '/confidentialite',
    load: () => import('./PrivacyPage.svelte'),
    title: 'Confidentialité',
    crumbs: [{ label: 'Confidentialité' }],
    access: 'public',
    narrowOk: true,
  },
  {
    path: '/a-propos',
    load: () => import('./AboutPage.svelte'),
    title: 'À propos',
    crumbs: [{ label: 'À propos' }],
    access: 'public',
    narrowOk: true,
  },
];
