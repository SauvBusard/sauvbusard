import type { Me } from '../../lib/session/types';

export const TUTORIAL_VERSION = 1;

export type ChapterId = 'basics' | 'entry' | 'map' | 'nests' | 'analysis' | 'account' | 'admin';

export type Audience = 'any' | 'member' | 'admin';

export interface ChapterMeta {
  id: ChapterId;
  title: string;
  audience: Audience;
  since: number;
  paths: string[];
}

export const CATALOG: ChapterMeta[] = [
  { id: 'basics', title: 'Prise en main', audience: 'member', since: 1, paths: ['/compte/preferences'] },
  { id: 'entry', title: 'Saisir une observation ou un nid', audience: 'member', since: 1, paths: ['/observations/nouvelle', '/nids/nouveau', '/observations/serie'] },
  { id: 'map', title: 'La carte', audience: 'member', since: 1, paths: ['/carte', '/observations'] },
  { id: 'nests', title: 'Suivre les nids', audience: 'member', since: 1, paths: ['/nids', '/nids/*'] },
  { id: 'analysis', title: 'Analyse', audience: 'member', since: 1, paths: ['/analyse', '/analyse/*', '/sql', '/donnees', '/donnees/*'] },
  { id: 'account', title: 'Mon compte et la sécurité', audience: 'any', since: 1, paths: ['/compte', '/compte/*', '/corbeille'] },
  { id: 'admin', title: 'Administration', audience: 'admin', since: 1, paths: ['/admin', '/admin/*'] },
];

export interface Viewer {
  role: Me['role'];
  approved: boolean;
}

export function viewerOf(me: Pick<Me, 'role' | 'status'> | null, blocked: boolean): Viewer | null {
  if (!me) return null;
  return { role: me.role, approved: me.status === 'active' && !blocked };
}

export function allowed(meta: Pick<ChapterMeta, 'audience'>, viewer: Viewer): boolean {
  if (meta.audience === 'any') return true;
  if (!viewer.approved) return false;
  return meta.audience === 'member' || viewer.role === 'admin';
}

export function chaptersFor(viewer: Viewer | null): ChapterMeta[] {
  return viewer ? CATALOG.filter((c) => allowed(c, viewer)) : [];
}

function matches(pattern: string, path: string): boolean {
  return pattern.endsWith('/*') ? path.startsWith(pattern.slice(0, -1)) : pattern === path;
}

export function chapterForPath(path: string, viewer: Viewer | null): ChapterMeta | null {
  return chaptersFor(viewer).find((c) => c.paths.some((p) => matches(p, path))) ?? null;
}
