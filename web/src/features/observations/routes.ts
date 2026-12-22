import type { RouteDef } from '../../app/types';

export const routes: RouteDef[] = [
  {
    path: '/observations/:id',
    load: () => import('./DetailPage.svelte'),
    title: 'Observation',
    crumbs: (p) => [{ label: 'Terrain' }, { label: 'Observations', path: '/observations' }, { label: p.id?.slice(0, 8) ?? '' }],
    access: 'user',
  },
];
