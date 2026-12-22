export interface Box {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface Size {
  w: number;
  h: number;
}

export type Side = 'top' | 'bottom' | 'left' | 'right' | 'center';

export interface Placement {
  x: number;
  y: number;
  side: Side;
  arrow: number | null;
  overlap: boolean;
}

const clamp = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), Math.max(lo, hi));

export function padBox(b: Box, pad: number): Box {
  return { x: b.x - pad, y: b.y - pad, w: b.w + pad * 2, h: b.h + pad * 2 };
}

export function intersect(a: Box, b: Box): Box | null {
  const x = Math.max(a.x, b.x);
  const y = Math.max(a.y, b.y);
  const r = Math.min(a.x + a.w, b.x + b.w);
  const bottom = Math.min(a.y + a.h, b.y + b.h);
  return r > x && bottom > y ? { x, y, w: r - x, h: bottom - y } : null;
}

export function visibleBox(rect: Box, clips: Box[], view: Size): Box | null {
  let box: Box | null = intersect(rect, { x: 0, y: 0, w: view.w, h: view.h });
  for (const clip of clips) {
    if (!box) return null;
    box = intersect(box, clip);
  }
  return box;
}

export function needsScroll(rect: Box, visible: Box | null, view: Size): boolean {
  if (rect.w === 0 || rect.h === 0) return false;
  if (!visible) return true;
  const ratio = (visible.w * visible.h) / (rect.w * rect.h);
  return ratio < 0.98 && (rect.h <= view.h || visible.h < view.h / 2);
}

export function radiusOf(css: string, pad: number, box: Size): number {
  const first = Number.parseFloat(css);
  const base = Number.isFinite(first) ? first : 0;
  return Math.max(0, Math.min(base + pad, box.w / 2, box.h / 2));
}

export function cutoutPath(view: Size, hole: Box | null, r: number): string {
  const outer = `M0 0H${view.w}V${view.h}H0Z`;
  if (!hole) return outer;
  const { x, y, w, h } = hole;
  const k = Math.min(r, w / 2, h / 2);
  const f = (n: number) => Math.round(n * 100) / 100;
  return (
    `${outer}M${f(x + k)} ${f(y)}H${f(x + w - k)}A${f(k)} ${f(k)} 0 0 1 ${f(x + w)} ${f(y + k)}` +
    `V${f(y + h - k)}A${f(k)} ${f(k)} 0 0 1 ${f(x + w - k)} ${f(y + h)}` +
    `H${f(x + k)}A${f(k)} ${f(k)} 0 0 1 ${f(x)} ${f(y + h - k)}` +
    `V${f(y + k)}A${f(k)} ${f(k)} 0 0 1 ${f(x + k)} ${f(y)}Z`
  );
}

export interface PlaceOptions {
  gap: number;
  margin: number;
  arrowInset: number;
  prefer?: Side[];
}

export function place(hole: Box | null, pop: Size, view: Size, opts: PlaceOptions): Placement {
  const { gap, margin, arrowInset } = opts;
  if (!hole) return { x: Math.round((view.w - pop.w) / 2), y: Math.round((view.h - pop.h) / 2), side: 'center', arrow: null, overlap: false };
  const space: Record<Exclude<Side, 'center'>, number> = {
    bottom: view.h - (hole.y + hole.h) - gap - margin,
    top: hole.y - gap - margin,
    right: view.w - (hole.x + hole.w) - gap - margin,
    left: hole.x - gap - margin,
  };
  const fits = (side: Exclude<Side, 'center'>) => (side === 'top' || side === 'bottom' ? space[side] >= pop.h : space[side] >= pop.w);
  const order = (opts.prefer?.filter((s): s is Exclude<Side, 'center'> => s !== 'center') ?? []).concat(['bottom', 'right', 'top', 'left']);
  let side = order.find(fits);
  let overlap = false;
  if (!side) {
    overlap = true;
    side = (['bottom', 'right', 'top', 'left'] as const).reduce((best, s) => {
      const area = (s === 'top' || s === 'bottom' ? space[s] * view.w : space[s] * view.h);
      const bestArea = best === 'top' || best === 'bottom' ? space[best] * view.w : space[best] * view.h;
      return area > bestArea ? s : best;
    }, 'bottom' as Exclude<Side, 'center'>);
  }
  const cx = hole.x + hole.w / 2;
  const cy = hole.y + hole.h / 2;
  let x: number;
  let y: number;
  let arrow: number;
  if (side === 'top' || side === 'bottom') {
    x = clamp(cx - pop.w / 2, margin, view.w - margin - pop.w);
    y = side === 'bottom' ? hole.y + hole.h + gap : hole.y - gap - pop.h;
    y = clamp(y, margin, view.h - margin - pop.h);
    arrow = clamp(cx - x, arrowInset, pop.w - arrowInset);
  } else {
    y = clamp(cy - pop.h / 2, margin, view.h - margin - pop.h);
    x = side === 'right' ? hole.x + hole.w + gap : hole.x - gap - pop.w;
    x = clamp(x, margin, view.w - margin - pop.w);
    arrow = clamp(cy - y, arrowInset, pop.h - arrowInset);
  }
  if (!overlap) overlap = intersect({ x, y, w: pop.w, h: pop.h }, hole) !== null;
  return { x: Math.round(x), y: Math.round(y), side, arrow: Math.round(arrow), overlap };
}

export function ease(t: number): number {
  const c = Math.min(1, Math.max(0, t));
  return 1 - (1 - c) ** 3;
}

export function lerpBox(a: Box, b: Box, t: number): Box {
  const k = ease(t);
  return { x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k, w: a.w + (b.w - a.w) * k, h: a.h + (b.h - a.h) * k };
}

export function sameBox(a: Box | null, b: Box | null, tolerance = 0.5): boolean {
  if (!a || !b) return a === b;
  return Math.abs(a.x - b.x) <= tolerance && Math.abs(a.y - b.y) <= tolerance && Math.abs(a.w - b.w) <= tolerance && Math.abs(a.h - b.h) <= tolerance;
}
