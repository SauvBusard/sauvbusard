import MapIcon from '@lucide/svelte/icons/map';
import CircleDotIcon from '@lucide/svelte/icons/circle-dot';
import DiamondIcon from '@lucide/svelte/icons/diamond';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/carte',
    load: () => import('./MapPage.svelte'),
    title: 'Carte',
    crumbs: [{ label: 'Terrain' }, { label: 'Carte' }],
    access: 'user',
    flush: true,
    nav: { group: 'field', icon: MapIcon, order: 10, testid: TID.nav.map, goKey: 'c' },
  },
  {
    path: '/observations',
    load: () => import('./ObservationsPage.svelte'),
    title: 'Observations',
    crumbs: [{ label: 'Terrain' }, { label: 'Observations' }],
    access: 'user',
    flush: true,
    nav: { group: 'field', icon: CircleDotIcon, order: 20, testid: TID.nav.observations, goKey: 'o' },
  },
  {
    path: '/nids',
    load: () => import('./NestsPage.svelte'),
    title: 'Nids',
    crumbs: [{ label: 'Terrain' }, { label: 'Nids' }],
    access: 'user',
    flush: true,
    nav: { group: 'field', icon: DiamondIcon, order: 30, testid: TID.nav.nests, goKey: 'n' },
  },
];
