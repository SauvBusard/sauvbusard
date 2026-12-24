import type { RouteDef } from '../../app/types';

export const routes: RouteDef[] = [
  {
    path: '/glossaire',
    load: () => import('./GlossaryPage.svelte'),
    title: 'Glossaire',
    crumbs: [{ label: 'Aide' }, { label: 'Glossaire' }],
    access: 'user',
    narrowOk: true,
  },
];
