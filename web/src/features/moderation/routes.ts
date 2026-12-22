import FlagIcon from '@lucide/svelte/icons/flag';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/admin/signalements',
    load: () => import('./ReportsPage.svelte'),
    title: 'Signalements',
    crumbs: [{ label: 'Administration', path: '/admin' }, { label: 'Signalements' }],
    access: 'admin',
    narrowOk: true,
    nav: { group: 'admin', icon: FlagIcon, order: 30, label: 'Signalements', testid: TID.nav, count: 'reports', goKey: 'r' },
  },
];
