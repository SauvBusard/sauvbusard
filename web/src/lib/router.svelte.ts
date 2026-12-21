import { config } from './config';
import { pathToRoute, routeHref, type RouteId, type RouteName } from './routes';

export const router = $state({ route: pathToRoute(window.location.pathname, config.base) as RouteId });

export function href(id: RouteName): string {
  return routeHref(id, config.base);
}

export function navigate(id: RouteName): void {
  const target = href(id);
  if (window.location.pathname !== target) window.history.pushState({}, '', target);
  router.route = id;
  window.scrollTo(0, 0);
}

window.addEventListener('popstate', () => {
  router.route = pathToRoute(window.location.pathname, config.base);
});
