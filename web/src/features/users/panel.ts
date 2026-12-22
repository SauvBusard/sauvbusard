import type { PanelDef } from '../../app/types';

export const panel: PanelDef = { kind: 'user', load: () => import('./Panel.svelte') };
