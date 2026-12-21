import Trash2Icon from '@lucide/svelte/icons/trash-2';
import type { RouteDef } from '../../app/types';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/corbeille',
    load: () => import('./TrashPage.svelte'),
    title: 'Ma corbeille',
    crumbs: [{ label: 'Ma corbeille' }],
    access: 'user',
    nav: { group: 'footer', icon: Trash2Icon, order: 10, label: 'Ma corbeille', testid: TID.nav, count: 'trash' },
  },
];
