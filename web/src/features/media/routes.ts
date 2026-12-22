import ImagesIcon from '@lucide/svelte/icons/images';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/medias',
    load: () => import('./LibraryPage.svelte'),
    title: 'Photothèque',
    crumbs: [{ label: 'Terrain' }, { label: 'Photothèque' }],
    access: 'user',
    nav: { group: 'field', icon: ImagesIcon, order: 40, testid: TID.nav.media, goKey: 'm' },
  },
];
