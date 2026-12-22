export type QueueAction = 'next' | 'previous' | 'approve' | 'reject' | 'toggle' | 'view';

export interface KeyLike {
  key: string;
  ctrlKey: boolean;
  metaKey: boolean;
  altKey: boolean;
  shiftKey: boolean;
}

const KEYS: Record<string, QueueAction> = {
  j: 'next',
  ArrowDown: 'next',
  k: 'previous',
  ArrowUp: 'previous',
  a: 'approve',
  r: 'reject',
  x: 'toggle',
  c: 'view',
};

export function queueAction(event: KeyLike): QueueAction | null {
  if (event.ctrlKey || event.metaKey || event.altKey || event.shiftKey) return null;
  return KEYS[event.key] ?? null;
}

export function moveActive(ids: string[], active: string | null, direction: 'next' | 'previous'): string | null {
  if (!ids.length) return null;
  const index = active === null ? -1 : ids.indexOf(active);
  if (index < 0) return direction === 'next' ? ids[0]! : ids[ids.length - 1]!;
  const next = direction === 'next' ? Math.min(ids.length - 1, index + 1) : Math.max(0, index - 1);
  return ids[next]!;
}

export function afterRemoval(ids: string[], removed: string[], active: string | null): string | null {
  const gone = new Set(removed);
  const remaining = ids.filter((id) => !gone.has(id));
  if (!remaining.length) return null;
  if (active === null) return remaining[0]!;
  const from = ids.indexOf(active);
  if (from < 0) return remaining[0]!;
  for (let i = from; i < ids.length; i++) if (!gone.has(ids[i]!)) return ids[i]!;
  return remaining[remaining.length - 1]!;
}
