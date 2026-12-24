export type Pt = [number, number];

export interface Shape {
  points: Pt[];
  closed: boolean;
}

export interface Pick {
  code: string;
  name: string;
}

export type Geometry = { type: 'Polygon'; coordinates: number[][][] } | { type: 'MultiPolygon'; coordinates: number[][][][] };

export interface ZoneSource {
  drawn: Pt[][];
  departements: Pick[];
  communes: Pick[];
  imported: Geometry | null;
}

export interface Draft {
  shapes: Shape[];
  departements: Pick[];
  communes: Pick[];
  imported: Geometry | null;
}

export const MIN_POINTS = 3;

export const emptyDraft = (): Draft => ({ shapes: [], departements: [], communes: [], imported: null });

export function activeShape(shapes: Shape[]): number {
  const last = shapes.length - 1;
  return last >= 0 && !shapes[last]!.closed ? last : -1;
}

export function addPoint(shapes: Shape[], pt: Pt): Shape[] {
  const i = activeShape(shapes);
  if (i < 0) return [...shapes, { points: [pt], closed: false }];
  return shapes.map((s, k) => (k === i ? { ...s, points: [...s.points, pt] } : s));
}

export function startShape(shapes: Shape[]): Shape[] {
  return activeShape(shapes) >= 0 ? shapes : [...shapes, { points: [], closed: false }];
}

export function canClose(shapes: Shape[]): boolean {
  const i = activeShape(shapes);
  return i >= 0 && shapes[i]!.points.length >= MIN_POINTS;
}

export function closeShape(shapes: Shape[]): Shape[] {
  const i = activeShape(shapes);
  if (!canClose(shapes)) return shapes;
  return shapes.map((s, k) => (k === i ? { ...s, closed: true } : s));
}

export function movePoint(shapes: Shape[], si: number, pi: number, pt: Pt): Shape[] {
  return shapes.map((s, k) => (k === si ? { ...s, points: s.points.map((p, j) => (j === pi ? pt : p)) } : s));
}

export function insertPoint(shapes: Shape[], si: number, after: number, pt: Pt): Shape[] {
  return shapes.map((s, k) => (k === si ? { ...s, points: [...s.points.slice(0, after + 1), pt, ...s.points.slice(after + 1)] } : s));
}

export function removePoint(shapes: Shape[], si: number, pi: number): Shape[] {
  const next = shapes.map((s, k) => (k === si ? { ...s, points: s.points.filter((_, j) => j !== pi) } : s));
  const s = next[si];
  if (!s) return next;
  if (s.points.length === 0 || (s.closed && s.points.length < MIN_POINTS)) return next.filter((_, k) => k !== si);
  return next;
}

export function removeShape(shapes: Shape[], si: number): Shape[] {
  return shapes.filter((_, k) => k !== si);
}

export function edges(shape: Shape): { after: number; mid: Pt }[] {
  const n = shape.points.length;
  const last = shape.closed ? n : n - 1;
  const out: { after: number; mid: Pt }[] = [];
  for (let i = 0; i < last; i++) {
    const a = shape.points[i]!;
    const b = shape.points[(i + 1) % n]!;
    out.push({ after: i, mid: [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2] });
  }
  return out;
}

export function toSource(draft: Draft): ZoneSource {
  return {
    drawn: draft.shapes.filter((s) => s.closed).map((s) => s.points),
    departements: draft.departements,
    communes: draft.communes,
    imported: draft.imported,
  };
}

export function isEmpty(source: ZoneSource): boolean {
  return source.drawn.length === 0 && source.departements.length === 0 && source.communes.length === 0 && !source.imported;
}

export function openShapes(draft: Draft): number {
  return draft.shapes.filter((s) => !s.closed).length;
}

export function fromSector(source: Partial<ZoneSource> | null | undefined, geometry: Geometry): Draft {
  if (!source) return { ...emptyDraft(), imported: geometry };
  return {
    shapes: (source.drawn ?? []).map((points) => ({ points, closed: true })),
    departements: source.departements ?? [],
    communes: source.communes ?? [],
    imported: source.imported ?? null,
  };
}

export function pointLabel(p: Pt): string {
  return `${p[1].toFixed(4)} N, ${p[0].toFixed(4)} E`;
}

export function matchesText(text: string, query: string): boolean {
  const norm = (s: string) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
  return norm(text).includes(norm(query.trim()));
}

