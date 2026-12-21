import type { PanelDef } from '../../app/types';

export const panel: PanelDef = { kind: 'media', load: () => import('./Panel.svelte') };
