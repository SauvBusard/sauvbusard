import CalendarCheckIcon from '@lucide/svelte/icons/calendar-check';
import RouteIcon from '@lucide/svelte/icons/route';
import type { RouteDef } from '../../app/types';
import { canSeeEffort } from './access';
import { TID } from './testids';

export const routes: RouteDef[] = [
  {
    path: '/journees',
    load: () => import('./MyDaysPage.svelte'),
    title: 'Mes journées',
    crumbs: [{ label: 'Terrain' }, { label: 'Mes journées' }],
    access: 'user',
    narrowOk: true,
    nav: { group: 'field', icon: CalendarCheckIcon, order: 40, label: 'Mes journées', testid: TID.navDays },
  },
  {
    path: '/effort',
    load: () => import('./EffortPage.svelte'),
    title: 'Effort de terrain',
    crumbs: [{ label: 'Terrain' }, { label: 'Effort de terrain' }],
    access: 'user',
    allow: canSeeEffort,
    nav: { group: 'field', icon: RouteIcon, order: 50, label: 'Effort de terrain', testid: TID.navEffort },
  },
];
