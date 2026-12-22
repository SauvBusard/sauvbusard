import type { RouteDef } from '../../app/types';

export const routes: RouteDef[] = [
  {
    path: '/nids/:id',
    load: () => import('./DetailPage.svelte'),
    title: 'Fiche de nid',
    crumbs: (p) => [{ label: 'Terrain' }, { label: 'Nids', path: '/nids' }, { label: p.id?.slice(0, 8) ?? '' }],
    access: 'user',
  },
];
