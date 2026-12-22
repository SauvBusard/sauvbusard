import { panel as media } from '../features/media/panel';
import { panel as nests } from '../features/nests/panel';
import { panel as observations } from '../features/observations/panel';
import { panel as users } from '../features/users/panel';
import type { PanelDef, PanelKind } from './types';

export const PANELS: Record<PanelKind, PanelDef> = Object.fromEntries(
  [observations, nests, users, media].map((p) => [p.kind, p]),
) as Record<PanelKind, PanelDef>;
