import { config } from './config';
import { normalizeUrl } from '../lib/url';
import { compile, matchPath, normalizePath, type Match } from './match';
import { guardedPop, hasUnsavedWork, LEAVE_MESSAGE } from '../lib/session/unsaved';
import { ROUTES } from './routes';

const compiled = compile(ROUTES);

function current(): { path: string; search: string; match: Match | null } {
  const path = normalizePath(window.location.pathname, config.base);
  return { path, search: window.location.search, match: matchPath(compiled, path) };
}

export const router = $state(current());

export function href(path: string): string {
  return `${config.base.replace(/\/$/, '')}${path}`;
}

function update(): void {
  const next = current();
  router.path = next.path;
  router.search = next.search;
  router.match = next.match;
}

export function navigate(to: string, options: { replace?: boolean; from?: string } = {}): void {
  const target = href(to);
  const state = { from: options.from ?? `${router.path}${router.search}` };
  if (options.replace) window.history.replaceState(state, '', target);
  else window.history.pushState(state, '', target);
  const samePath = normalizePath(new URL(target, window.location.origin).pathname, config.base) === router.path;
  shownUrl = `${window.location.pathname}${window.location.search}`;
  update();
  if (!samePath) window.scrollTo(0, 0);
}

let shownUrl = `${window.location.pathname}${window.location.search}`;

export function installRouter(): () => void {
  const onPop = () => {
    const verdict = guardedPop(hasUnsavedWork(), () => window.confirm(LEAVE_MESSAGE));
    if (verdict === 'stay') {
      window.history.pushState(window.history.state, '', shownUrl);
      return;
    }
    shownUrl = `${window.location.pathname}${window.location.search}`;
    update();
  };
  const onBeforeUnload = (event: BeforeUnloadEvent) => {
    if (!hasUnsavedWork()) return;
    event.preventDefault();
    event.returnValue = '';
  };
  const onUrl = () => {
    shownUrl = `${window.location.pathname}${window.location.search}`;
    router.search = window.location.search;
  };
  const onClick = (event: MouseEvent) => {
    if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    const anchor = (event.target as Element | null)?.closest?.('a');
    if (!anchor || anchor.target === '_blank' || anchor.hasAttribute('download') || anchor.dataset.external !== undefined) return;
    const url = new URL(anchor.href, window.location.href);
    if (url.origin !== window.location.origin) return;
    const base = config.base.replace(/\/$/, '');
    if (base && !url.pathname.startsWith(base)) return;
    if (url.pathname === window.location.pathname && url.search === window.location.search && url.hash) return;
    event.preventDefault();
    navigate(`${normalizePath(url.pathname, config.base)}${url.search}${url.hash}`);
  };
  normalizeUrl();
  window.addEventListener('popstate', onPop);
  window.addEventListener('popstate', normalizeUrl);
  window.addEventListener('beforeunload', onBeforeUnload);
  window.addEventListener('sb:urlchange', onUrl);
  document.addEventListener('click', onClick);
  return () => {
    window.removeEventListener('popstate', onPop);
    window.removeEventListener('beforeunload', onBeforeUnload);
    window.removeEventListener('popstate', normalizeUrl);
    window.removeEventListener('sb:urlchange', onUrl);
    document.removeEventListener('click', onClick);
  };
}
