import type * as PlotNs from '@observablehq/plot';
import type { Cell } from '../../lib/export/csv';
import { svgToPngBlob } from '../../lib/export/download';
import type { Palette } from '../../lib/opendata/plot.svelte';

export type ChartKind = 'bar' | 'line' | 'dot' | 'area' | 'hist';

export const CHART_KINDS: { value: ChartKind; label: string }[] = [
  { value: 'bar', label: 'Barres' },
  { value: 'line', label: 'Lignes' },
  { value: 'dot', label: 'Points' },
  { value: 'area', label: 'Aires' },
  { value: 'hist', label: 'Histogramme' },
];

export interface ChartSpec {
  kind: ChartKind;
  columns: string[];
  rows: Cell[][];
  x: string;
  y: string;
  color: string;
}

export const CHART_ROW_LIMIT = 5000;
const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;

export function isNumericColumn(rows: Cell[][], index: number): boolean {
  const sample = rows.slice(0, 200);
  return sample.length > 0 && sample.every((r) => r[index] === null || typeof r[index] === 'number');
}

export function defaultAxes(columns: string[], rows: Cell[][]): { x: string; y: string; color: string } {
  const yIndex = columns.findIndex((_, i) => i > 0 && isNumericColumn(rows, i));
  const x = columns[0] ?? '';
  const y = columns[yIndex >= 0 ? yIndex : Math.min(1, columns.length - 1)] ?? '';
  return { x, y, color: '' };
}

type Datum = Record<string, string | number | Date | boolean | null>;

export function toData(spec: ChartSpec, limit = CHART_ROW_LIMIT): { data: Datum[]; xKind: 'number' | 'date' | 'text' } {
  const xi = spec.columns.indexOf(spec.x);
  const xKind = isNumericColumn(spec.rows, xi)
    ? 'number'
    : spec.rows.slice(0, 200).every((r) => typeof r[xi] === 'string' && ISO_DATE.test(r[xi] as string))
      ? 'date'
      : 'text';
  const data = spec.rows.slice(0, limit).map((r) => {
    const d: Datum = {};
    spec.columns.forEach((c, i) => {
      const v = r[i] ?? null;
      d[c] = i === xi && xKind === 'date' && typeof v === 'string' ? new Date(`${v}T00:00:00Z`) : v;
    });
    return d;
  });
  return { data, xKind };
}

export function categories(spec: ChartSpec): string[] {
  const ci = spec.columns.indexOf(spec.color);
  if (ci < 0) return [];
  return [...new Set(spec.rows.slice(0, CHART_ROW_LIMIT).map((r) => String(r[ci] ?? '')))].slice(0, 12);
}

export function colorRange(cats: string[], p: Palette): string[] {
  if (cats.length > 0 && cats.every((c) => c in p.species)) return cats.map((c) => p.species[c]!);
  return cats.map((_, i) => p.series[i % p.series.length]!);
}

export function chartOptions(Plot: typeof PlotNs, spec: ChartSpec, p: Palette, width: number, height = 360): PlotNs.PlotOptions | null {
  if (!spec.x || (!spec.y && spec.kind !== 'hist') || spec.rows.length === 0) return null;
  const { data, xKind } = toData(spec, spec.kind === 'hist' ? 100_000 : CHART_ROW_LIMIT);
  const cats = categories(spec);
  const hasColor = cats.length > 0;
  const fill = hasColor ? spec.color : p.primary;
  const x = spec.x;
  const y = spec.y;
  const common = { tip: true };
  let mark: PlotNs.Markish;
  if (spec.kind === 'hist') {
    mark = Plot.rectY(data, Plot.binX({ y: 'count' }, { x, fill, ...common } as PlotNs.BinXInputs<PlotNs.RectYOptions>));
  } else if (spec.kind === 'bar') {
    mark = Plot.barY(data, { x, y, fill, ...common });
  } else if (spec.kind === 'line') {
    mark = Plot.lineY(data, { x, y, stroke: hasColor ? spec.color : p.primary, strokeWidth: 2, ...common });
  } else if (spec.kind === 'area') {
    mark = Plot.areaY(data, { x, y, fill, fillOpacity: 0.55, ...common });
  } else {
    mark = Plot.dot(data, { x, y, fill, r: 4, ...common });
  }
  const band = spec.kind === 'bar' || xKind === 'text';
  return {
    width,
    height,
    marginLeft: 56,
    marginBottom: data.length > 12 && band ? 70 : 40,
    style: { background: 'transparent', color: p.text, fontSize: '12px', fontFamily: p.font, overflow: 'visible' },
    x: { label: x, ...(band ? { type: 'band' as const } : {}), tickRotate: data.length > 12 && band ? -40 : 0 },
    y: { label: spec.kind === 'hist' ? 'Effectif' : y, grid: true, nice: true },
    color: hasColor ? { domain: cats, range: colorRange(cats, p) } : undefined,
    marks: [Plot.ruleY([0], { stroke: p.muted }), mark],
  };
}

export interface PngMeta {
  title: string;
  subtitle: string;
  footer: string;
  legend: { label: string; color: string }[];
}

export async function composePng(svg: SVGSVGElement, meta: PngMeta, p: Palette): Promise<Blob> {
  const scale = 2;
  const chart = await createImageBitmap(await svgToPngBlob(svg, scale));
  const pad = 24 * scale;
  const headH = (meta.legend.length ? 76 : 56) * scale;
  const footH = 36 * scale;
  const canvas = document.createElement('canvas');
  canvas.width = chart.width + pad * 2;
  canvas.height = headH + chart.height + footH;
  const ctx = canvas.getContext('2d')!;
  ctx.fillStyle = p.surface;
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.fillStyle = p.text;
  ctx.font = `600 ${18 * scale}px ${p.font}`;
  ctx.fillText(meta.title, pad, 30 * scale, canvas.width - pad * 2);
  ctx.fillStyle = p.muted;
  ctx.font = `${12 * scale}px ${p.font}`;
  ctx.fillText(meta.subtitle, pad, 50 * scale, canvas.width - pad * 2);
  let lx = pad;
  for (const item of meta.legend) {
    ctx.fillStyle = item.color;
    ctx.fillRect(lx, 62 * scale, 10 * scale, 10 * scale);
    ctx.fillStyle = p.text;
    ctx.fillText(item.label, lx + 14 * scale, 71 * scale);
    lx += 14 * scale + ctx.measureText(item.label).width + 16 * scale;
  }
  ctx.drawImage(chart, pad, headH);
  ctx.fillStyle = p.muted;
  ctx.fillText(meta.footer, pad, canvas.height - 14 * scale, canvas.width - pad * 2);
  return new Promise((resolve, reject) => canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('Export PNG impossible.'))), 'image/png'));
}
