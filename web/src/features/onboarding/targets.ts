export type Target = string | string[];

export function selectorsOf(target: Target): string[] {
  return (Array.isArray(target) ? target : [target]).map((t) => (/^[a-z][a-z0-9_]*(\.[a-z0-9_]+)*$/.test(t) ? `[data-testid="${t}"]` : t));
}

export function firstVisible<T>(selectors: string[], query: (selector: string) => T[], visible: (el: T) => boolean): T | null {
  for (const selector of selectors) {
    for (const el of query(selector)) if (visible(el)) return el;
  }
  return null;
}

export interface TargetHost<T> {
  find: () => T | null;
  settled: () => boolean;
  watch: (notify: () => void) => () => void;
  later: (fn: () => void, ms: number) => () => void;
}

export function waitForTarget<T>(host: TargetHost<T>, timeoutMs = 10_000): { promise: Promise<T | null>; cancel: () => void } {
  let settle: (value: T | null) => void = () => {};
  const promise = new Promise<T | null>((resolve) => (settle = resolve));
  let done = false;
  let stopWatching = () => {};
  let stopTimer = () => {};
  const finish = (value: T | null) => {
    if (done) return;
    done = true;
    stopWatching();
    stopTimer();
    settle(value);
  };
  const check = () => {
    const found = host.find();
    if (found) finish(found);
    else if (host.settled()) finish(null);
  };
  check();
  if (!done) {
    stopWatching = host.watch(check);
    stopTimer = host.later(() => finish(host.find()), timeoutMs);
  }
  return { promise, cancel: () => finish(null) };
}

export function pathOf(route: string): string {
  const q = route.indexOf('?');
  return q === -1 ? route : route.slice(0, q);
}

export function routeMatches(pattern: string, path: string): boolean {
  const want = pathOf(pattern).split('/');
  const have = path.split('/');
  return want.length === have.length && want.every((seg, i) => seg === '*' || seg === have[i]);
}
