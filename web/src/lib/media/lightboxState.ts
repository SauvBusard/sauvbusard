export const MIN_ZOOM = 1;
export const MAX_ZOOM = 6;

export function clampZoom(zoom: number): number {
  if (!Number.isFinite(zoom)) return MIN_ZOOM;
  return Math.min(MAX_ZOOM, Math.max(MIN_ZOOM, Math.round(zoom * 100) / 100));
}

export function stepZoom(zoom: number, direction: 1 | -1): number {
  return clampZoom(direction > 0 ? zoom * 1.4 : zoom / 1.4);
}

export function stepIndex(index: number, count: number, direction: 1 | -1): number {
  if (count <= 0) return 0;
  return Math.min(count - 1, Math.max(0, index + direction));
}

export function wrapIndex(index: number, count: number): number {
  if (count <= 0) return 0;
  return ((index % count) + count) % count;
}

export function clampPan(offset: number, zoom: number, viewport: number): number {
  const limit = Math.max(0, (viewport * (zoom - 1)) / 2);
  return Math.min(limit, Math.max(-limit, offset));
}

export function removeItem<T extends { id: string }>(items: T[], index: number, id: string): { items: T[]; index: number } {
  const next = items.filter((i) => i.id !== id);
  const removedBefore = items.findIndex((i) => i.id === id);
  let nextIndex = index;
  if (removedBefore >= 0 && removedBefore < index) nextIndex = index - 1;
  return { items: next, index: Math.min(Math.max(0, nextIndex), Math.max(0, next.length - 1)) };
}

export function formatDuration(ms: number | null | undefined): string | null {
  if (ms === null || ms === undefined || !Number.isFinite(ms)) return null;
  const total = Math.max(0, Math.round(ms / 1000));
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
}
