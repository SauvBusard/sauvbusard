export interface HeadingHost<T> {
  find: () => T | null;
  watch: (notify: () => void) => () => void;
  later: (fn: () => void, ms: number) => () => void;
}

export function whenHeading<T>(host: HeadingHost<T>, timeoutMs = 8000): { promise: Promise<T | null>; cancel: () => void } {
  let settle: (value: T | null) => void = () => {};
  const promise = new Promise<T | null>((resolve) => (settle = resolve));
  const found = host.find();
  if (found) {
    settle(found);
    return { promise, cancel: () => {} };
  }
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
  stopWatching = host.watch(() => {
    const next = host.find();
    if (next) finish(next);
  });
  stopTimer = host.later(() => finish(null), timeoutMs);
  return { promise, cancel: () => finish(null) };
}

export function focusLostWithPage<T extends { isConnected: boolean }>(active: T | null, body: T | null, inPage: (node: T) => boolean): boolean {
  return !active || active === body || !active.isConnected || inPage(active);
}
