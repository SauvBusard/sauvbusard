import type { PanelDef } from '../../app/types';

export const panel: PanelDef = { kind: 'nest', load: () => import('./Panel.svelte') };
