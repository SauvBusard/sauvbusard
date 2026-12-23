import TerminalIcon from '@lucide/svelte/icons/terminal';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/sql',
    load: () => import('./SqlPage.svelte'),
    title: 'Atelier SQL',
    crumbs: [{ label: 'Analyse', path: '/analyse' }, { label: 'Atelier SQL' }],
    access: 'user',
    grade: 'data_manager',
    snapshot: true,
    nav: { group: 'analysis', icon: TerminalIcon, order: 80, testid: TID.nav, goKey: 's' },
  },
];
