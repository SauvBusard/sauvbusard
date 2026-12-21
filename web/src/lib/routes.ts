export type RouteName = 'dashboard' | 'phenologie' | 'nids' | 'marques' | 'sql' | 'donnees';
export type RouteId = RouteName | 'notfound';

export const PATHS: Record<RouteName, string> = {
  dashboard: '/',
  phenologie: '/phenologie',
  nids: '/nids',
  marques: '/marques',
  sql: '/sql',
  donnees: '/donnees',
};

export function pathToRoute(pathname: string, base: string): RouteId {
  let path = pathname.startsWith(base) ? pathname.slice(base.length - 1) : pathname;
  path = path.replace(/\/+$/, '') || '/';
  const hit = (Object.entries(PATHS) as [RouteName, string][]).find(([, p]) => p === path);
  return hit ? hit[0] : 'notfound';
}

export function routeHref(id: RouteName, base: string): string {
  return `${base.replace(/\/$/, '')}${PATHS[id]}`;
}
