import type { RouteDef } from '../../app/types';

export const routes: RouteDef[] = [
  {
    path: '/observations/nouvelle',
    load: () => import('./ObservationFormPage.svelte'),
    title: 'Nouvelle observation',
    crumbs: [{ label: 'Terrain' }, { label: 'Observations', path: '/observations' }, { label: 'Nouvelle observation' }],
    access: 'user',
  },
  {
    path: '/observations/serie',
    load: () => import('./SeriesPage.svelte'),
    title: 'Saisie en série',
    crumbs: [{ label: 'Terrain' }, { label: 'Observations', path: '/observations' }, { label: 'Saisie en série' }],
    access: 'user',
  },
  {
    path: '/nids/nouveau',
    load: () => import('./NestFormPage.svelte'),
    title: 'Nouveau nid',
    crumbs: [{ label: 'Terrain' }, { label: 'Nids', path: '/nids' }, { label: 'Nouveau nid' }],
    access: 'user',
  },
];
