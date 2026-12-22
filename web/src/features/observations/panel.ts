import type { PanelDef } from '../../app/types';

export const panel: PanelDef = { kind: 'observation', load: () => import('./Panel.svelte') };
