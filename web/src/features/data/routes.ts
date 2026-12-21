import DownloadIcon from '@lucide/svelte/icons/download';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/donnees',
    load: () => import('./DataPage.svelte'),
    title: 'Données ouvertes',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Données ouvertes' }],
    access: 'public',
    snapshot: true,
    nav: { group: 'analysis', icon: DownloadIcon, order: 90, testid: TID.nav, goKey: 'd' },
  },
];
