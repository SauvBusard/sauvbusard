import DownloadIcon from '@lucide/svelte/icons/download';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/donnees',
    load: () => import('./DataPage.svelte'),
    title: 'Jeux de données',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Jeux de données' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: DownloadIcon, order: 90, testid: TID.nav, goKey: 'd' },
  },
  {
    path: '/donnees/dictionnaire',
    load: () => import('./DictionaryPage.svelte'),
    title: 'Dictionnaire des colonnes',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Jeux de données', path: '/donnees' }, { label: 'Dictionnaire' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
  },
];
