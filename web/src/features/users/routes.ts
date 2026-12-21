import type { RouteDef } from '../../app/types';

export const routes: RouteDef[] = [
  {
    path: '/utilisateurs/:id',
    load: () => import('./DetailPage.svelte'),
    title: 'Profil',
    crumbs: (p) => [{ label: 'Utilisateurs' }, { label: 'Profil' }],
    access: 'user',
  },
];
