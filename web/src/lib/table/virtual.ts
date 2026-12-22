export const VIRTUALIZE_FROM = 200;
export const OVERSCAN = 10;

export interface Window {
  start: number;
  end: number;
  offset: number;
  total: number;
}

export function windowFor(count: number, rowHeight: number, scrollTop: number, viewport: number): Window {
  if (count < VIRTUALIZE_FROM) return { start: 0, end: count, offset: 0, total: count * rowHeight };
  const first = Math.floor(Math.max(0, scrollTop) / rowHeight);
  const visible = Math.ceil(Math.max(viewport, rowHeight) / rowHeight);
  const start = Math.max(0, first - OVERSCAN);
  const end = Math.min(count, first + visible + OVERSCAN);
  return { start, end, offset: start * rowHeight, total: count * rowHeight };
}

export function scrollTopToReveal(index: number, rowHeight: number, scrollTop: number, viewport: number, header: number): number {
  const top = index * rowHeight;
  const bottom = top + rowHeight;
  if (top < scrollTop) return top;
  if (bottom > scrollTop + viewport - header) return bottom - viewport + header;
  return scrollTop;
}
