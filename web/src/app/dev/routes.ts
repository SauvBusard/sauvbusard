import { config } from '../config';
import type { RouteDef } from '../types';

export const routes: RouteDef[] =
  config.dev || config.qa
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
