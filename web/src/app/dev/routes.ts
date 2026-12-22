import type { RouteDef } from '../types';

export const routes: RouteDef[] =
  import.meta.env.DEV || import.meta.env.VITE_QA === 'true'
    ? [
        {
          path: '/dev/composants',
          load: () => import('./GalleryPage.svelte'),
          title: 'Composants',
          crumbs: [{ label: 'Développement' }, { label: 'Composants' }],
          access: 'public',
        },
      ]
    : [];
