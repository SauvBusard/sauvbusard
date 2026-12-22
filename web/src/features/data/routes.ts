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
  {
    path: '/donnees/dictionnaire',
    load: () => import('./DictionaryPage.svelte'),
    title: 'Dictionnaire des colonnes',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Données ouvertes', path: '/donnees' }, { label: 'Dictionnaire' }],
    access: 'public',
    snapshot: true,
  },
];
