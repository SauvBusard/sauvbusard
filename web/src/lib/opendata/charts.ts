import * as Plot from '@observablehq/plot';
import type { Cell } from '../export/csv';
import { formatInt, formatNumber, NNBSP } from '../ui/format';
import type { Palette } from './plot.svelte';
import { MIN_N, wilson } from './stats';

export interface ChartSpec {
  title: string;
  subtitle: string;
  columns: string[];
  rows: Cell[][];
  summary: string;
  height: number;
  margins: { top: number; right: number; bottom: number; left: number };
  insufficient?: boolean;
  options: (p: Palette, width: number) => Plot.PlotOptions;
}

export interface Plain {
  [key: string]: unknown;
}

const SYMBOLS = ['circle', 'square', 'triangle', 'diamond', 'cross'] as const;
const DASHES = [undefined, '7 3', '2 3', '10 3 2 3', '5 2 1 2'];

export interface LegendEntry {
  label: string;
  color: string;
  symbol: (typeof SYMBOLS)[number];
}

export function legendMarks(entries: LegendEntry[], p: Palette, left: number, top: number): Plot.Markish[] {
  const marks: Plot.Markish[] = [];
  let x = 0;
  for (const e of entries) {
    marks.push(
      Plot.dot([0], { frameAnchor: 'top-left', dx: -left + 8 + x, dy: -top + 8, symbol: e.symbol, r: 4, stroke: e.color, fill: e.symbol === 'cross' ? e.color : p.surface, strokeWidth: 1.75 }),
      Plot.text([e.label], { frameAnchor: 'top-left', dx: -left + 20 + x, dy: -top + 8, textAnchor: 'start', fill: p.text, fontWeight: 600, fontSize: 12 }),
    );
    x += 34 + e.label.length * 6.4;
  }
  return marks;
}

const AXIS_FONT = '12px "IBM Plex Sans Variable", system-ui, sans-serif';
const AVERAGE_GLYPH = 6.3;
let probe: CanvasRenderingContext2D | null | undefined;

export function textWidth(text: string): number {
  if (probe === undefined) {
    probe = typeof document === 'undefined' ? null : document.createElement('canvas').getContext('2d');
    if (probe) probe.font = AXIS_FONT;
  }
  return probe ? probe.measureText(text).width : text.length * AVERAGE_GLYPH;
}

export const AXIS_GAP = 16;

export function leftMargin(labels: string[], width: number, { min = 96, share = 0.36 }: { min?: number; share?: number } = {}): number {
  const wanted = Math.ceil(Math.max(0, ...labels.map(textWidth))) + AXIS_GAP;
  return Math.max(min, Math.min(wanted, Math.floor(width * share)));
}

export function fitLabel(label: string, available: number, lines = 2): string {
  if (textWidth(label) <= available) return label;
  const words = label.split(' ');
  const out: string[] = [];
  let line = '';
  let used = 0;
  for (let i = 0; i < words.length; i++) {
    const next = line ? `${line} ${words[i]}` : words[i]!;
    if (textWidth(next) <= available || !line) {
      line = next;
      continue;
    }
    out.push(line);
    used++;
    line = words[i]!;
    if (used === lines - 1) {
      line = words.slice(i).join(' ');
      break;
    }
  }
  out.push(line);
  const last = out.length - 1;
  let text = out[last]!;
  if (textWidth(text) > available) {
    while (text.length > 1 && textWidth(`${text}…`) > available) text = text.slice(0, -1);
    out[last] = `${text.trimEnd()}…`;
  }
  return out.join('\n');
}

export function yTickFormat(left: number): (label: string) => string {
  return (label) => fitLabel(label, left - AXIS_GAP);
}

export function dodge(positions: number[], gap: number, min: number, max: number): number[] {
  const order = positions.map((p, i) => [p, i] as const).sort((a, b) => a[0] - b[0]);
  const placed = order.map(([p]) => Math.min(Math.max(p, min), max));
  for (let i = 1; i < placed.length; i++) placed[i] = Math.max(placed[i]!, placed[i - 1]! + gap);
  const over = placed.length ? placed[placed.length - 1]! - max : 0;
  if (over > 0) {
    placed[placed.length - 1] = max;
    for (let i = placed.length - 2; i >= 0; i--) placed[i] = Math.min(placed[i]!, placed[i + 1]! - gap);
  }
  const out = new Array<number>(positions.length);
  order.forEach(([, i], k) => (out[i] = placed[k]!));
  return out;
}

export function integerTicks(max: number, target = 6): number[] {
  const step = Math.max(1, Math.ceil(max / target));
  return Array.from({ length: Math.floor(max / step) + 1 }, (_, i) => i * step);
}

export const MARGINS = { top: 12, right: 16, bottom: 36, left: 48 };

export function baseOptions(p: Palette, width: number, spec: Pick<ChartSpec, 'height' | 'margins'>): Plot.PlotOptions {
  return {
    width,
    height: spec.height,
    marginTop: spec.margins.top,
    marginRight: spec.margins.right,
    marginBottom: spec.margins.bottom,
    marginLeft: spec.margins.left,
    style: { background: 'transparent', color: p.text, fontSize: '12px', fontFamily: p.font, overflow: 'visible' },
  };
}

export const pct = (v: number | null, digits = 0) => (v === null ? '–' : `${formatNumber(v * 100, digits)}${NNBSP}%`);

export interface RateItem {
  key: string;
  label: string;
  k: number;
  n: number;
  rate: number | null;
  low: number | null;
  high: number | null;
  small: boolean;
}

export function rateItems(rows: { key: string; label: string; k: number; n: number }[]): RateItem[] {
  return rows.map((r) => {
    const w = wilson(r.k, r.n);
    const small = r.n < MIN_N;
    return { ...r, rate: w.rate, low: small ? null : w.low, high: small ? null : w.high, small };
  });
}

export interface RateColumns {
  k: string;
  n: string;
  rate: string;
}

export const SUCCESS_COLUMNS: RateColumns = { k: 'Succès', n: 'Nids terminés (n)', rate: 'Taux de succès' };

export function rateTable(items: RateItem[], firstColumn: string, names: RateColumns = SUCCESS_COLUMNS): { columns: string[]; rows: Cell[][] } {
  return {
    columns: [firstColumn, names.k, names.n, names.rate, 'Borne basse', 'Borne haute', 'Remarque'],
    rows: items.map((r) => [
      r.label,
      r.k,
      r.n,
      r.rate === null ? null : Math.round(r.rate * 1000) / 1000,
      r.low === null ? null : Math.round(r.low * 1000) / 1000,
      r.high === null ? null : Math.round(r.high * 1000) / 1000,
      r.small ? 'Trop peu de données pour conclure' : '',
    ]),
  };
}

export function rateLabel(r: RateItem): string {
  return r.small ? `Trop peu de données (${formatInt(r.n)}) pour conclure` : `${pct(r.rate)} (n = ${formatInt(r.n)})`;
}

export function rateMarks(items: RateItem[], p: Palette, color: (r: RateItem) => string, selected: string | null = null): Plot.Markish[] {
  const solid = items.filter((r) => !r.small && r.rate !== null);
  const weak = items.filter((r) => r.small && r.rate !== null);
  const dim = (r: RateItem) => (selected && r.key !== selected ? 0.35 : 1);
  return [
    Plot.ruleX([0], { stroke: p.grid }),
    Plot.ruleY(solid, { y: 'label', x1: 'low', x2: 'high', stroke: p.muted, strokeWidth: 1.5, strokeOpacity: dim }),
    Plot.dot(solid, { y: 'label', x: 'rate', fill: color, r: 3.5, stroke: p.surface, strokeWidth: 1, fillOpacity: dim, tip: true, title: (r: RateItem) => `${r.label}\n${rateLabel(r)}` }),
    Plot.dot(weak, { y: 'label', x: 'rate', fill: 'none', stroke: p.weak, r: 3.5, strokeWidth: 1.5, tip: true, title: (r: RateItem) => `${r.label}\n${rateLabel(r)}` }),
    Plot.text(items, {
      y: 'label',
      x: (r: RateItem) => r.high ?? r.rate ?? 0,
      dx: 10,
      text: rateLabel,
      textAnchor: 'start',
      fill: (r: RateItem) => (r.small ? p.weak : p.text),
      fillOpacity: dim,
    }),
  ];
}

export function rateChartSpec(args: {
  title: string;
  subtitle: string;
  firstColumn: string;
  items: RateItem[];
  color?: (p: Palette) => (r: RateItem) => string;
  selected?: string | null;
  xLabel?: string;
  names?: RateColumns;
}): ChartSpec {
  const { items } = args;
  const table = rateTable(items, args.firstColumn, args.names);
  const height = Math.max(120, 34 * items.length + 56);
  const margins = { top: 8, right: 130, bottom: 40, left: 190 };
  const best = [...items].filter((r) => !r.small && r.rate !== null).sort((a, b) => (b.rate ?? 0) - (a.rate ?? 0))[0];
  return {
    title: args.title,
    subtitle: args.subtitle,
    columns: table.columns,
    rows: table.rows,
    height,
    margins,
    insufficient: items.length > 0 && items.every((r) => r.small),
    summary: `${items.length} groupes. ${best ? `Taux le plus élevé : ${best.label}, ${pct(best.rate)} sur ${best.n} nids terminés.` : 'Aucun groupe n’atteint 5 nids terminés.'}`,
    options: (p, width) => {
      const left = leftMargin(items.map((r) => r.label), width);
      return {
        ...baseOptions(p, width, { height, margins: { ...margins, left } }),
        x: { label: args.xLabel ?? 'Taux de succès, avec marge d’incertitude', domain: [0, 1], tickFormat: (d: number) => `${Math.round(d * 100)} %`, grid: true, ticks: 5 },
        y: { label: null, domain: items.map((r) => r.label), padding: 0.4, tickFormat: yTickFormat(left) },
        marks: rateMarks(items, p, args.color ? args.color(p) : () => p.primary, args.selected ?? null),
      };
    },
  };
}

export interface SerieRow {
  serie: string;
  wk: number;
  n: number;
}


export interface WeeklyOptions {
  colors: Record<string, string>;
  selected?: [number, number] | null;
  emphasis?: string;
  title: string;
  subtitle: string;
  height?: number;
  order?: string[];
}

export function weeklyChartSpec(rows: SerieRow[], opts: WeeklyOptions): ChartSpec {
  const found = [...new Set(rows.map((r) => r.serie))];
  const series = opts.order ? [...opts.order.filter((s) => found.includes(s)), ...found.filter((s) => !opts.order!.includes(s))] : found.sort();
  const weeks = rows.map((r) => r.wk);
  const lo = Math.min(14, ...weeks);
  const hi = Math.max(36, ...weeks);
  const first = weeks.length ? Math.min(...weeks) : lo;
  const last = weeks.length ? Math.max(...weeks) : hi;
  const height = opts.height ?? 300;
  const margins = { top: 34, right: 16, bottom: 40, left: 40 };
  const byWeek = new Map<number, Record<string, number>>();
  for (const r of rows) {
    const line = byWeek.get(r.wk) ?? {};
    line[r.serie] = r.n;
    byWeek.set(r.wk, line);
  }
  const filled: SerieRow[] = series.flatMap((serie) => {
    const own = new Map(rows.filter((r) => r.serie === serie).map((r) => [r.wk, r.n]));
    return Array.from({ length: last - first + 1 }, (_, i) => ({ serie, wk: first + i, n: own.get(first + i) ?? 0 }));
  });
  const weekList = [...byWeek.keys()].sort((a, b) => a - b);
  const total = rows.reduce((s, r) => s + r.n, 0);
  return {
    title: opts.title,
    subtitle: opts.subtitle,
    columns: ['Semaine ISO', ...series],
    rows: weekList.map((w) => [w, ...series.map((s) => byWeek.get(w)?.[s] ?? 0)]),
    height,
    margins,
    summary: `${series.length} courbe${series.length > 1 ? 's' : ''}, ${formatInt(total)} événements sur ${weekList.length} semaines.`,
    options: (p, width) => ({
      ...baseOptions(p, width, { height, margins }),
      x: { label: 'Semaine ISO', domain: [lo - 0.5, hi + 0.5], tickFormat: 'd', ticks: Math.min(12, hi - lo), grid: false },
      y: { label: null, grid: true, ticks: integerTicks(Math.max(1, ...filled.map((r) => r.n))), tickFormat: (d: number) => formatInt(d) },
      marks: [
        Plot.ruleY([0], { stroke: p.grid }),
        ...(opts.selected ? [Plot.rectX([{ a: opts.selected[0] - 0.5, b: opts.selected[1] + 0.5 }], { x1: 'a', x2: 'b', fill: p.primary, fillOpacity: 0.12 })] : []),
        ...series.flatMap((serie, i) => {
          const data = filled.filter((r) => r.serie === serie);
          const events = data.filter((r) => r.n > 0);
          const color = opts.colors[serie] ?? p.series[i % p.series.length]!;
          const strong = !opts.emphasis || opts.emphasis === serie;
          return [
            Plot.lineY(data, { x: 'wk', y: 'n', stroke: color, strokeWidth: strong ? 2.25 : 1.5, strokeDasharray: DASHES[i % DASHES.length] }),
            Plot.dot(events, { x: 'wk', y: 'n', stroke: color, fill: p.surface, symbol: SYMBOLS[i % SYMBOLS.length], r: 3, strokeWidth: 1.5, tip: true, title: (r: SerieRow) => `${serie}\nSemaine ${r.wk} : ${formatInt(r.n)}` }),
          ];
        }),
        ...legendMarks(
          series.map((serie, i) => ({ label: serie, color: opts.colors[serie] ?? p.series[i % p.series.length]!, symbol: SYMBOLS[i % SYMBOLS.length]! })),
          p,
          margins.left,
          margins.top,
        ),
      ],
    }),
  };
}

export interface PairedItem {
  label: string;
  group: 'with' | 'without';
  k: number;
  n: number;
}

export function pairedRateChartSpec(args: { title: string; subtitle: string; firstColumn: string; items: PairedItem[]; withLabel: string; withoutLabel: string }): ChartSpec {
  const labels = [...new Set(args.items.map((i) => i.label))];
  const rated = args.items.map((i) => {
    const w = wilson(i.k, i.n);
    const small = i.n < MIN_N;
    return { ...i, rate: w.rate, low: small ? null : w.low, high: small ? null : w.high, small };
  });
  const height = Math.max(150, 52 * labels.length + 70);
  const margins = { top: 28, right: 120, bottom: 40, left: 190 };
  const DY = { with: -8, without: 8 } as const;
  return {
    title: args.title,
    subtitle: args.subtitle,
    columns: [args.firstColumn, 'Intervention', 'Succès', 'Nids terminés (n)', 'Taux de succès', 'Borne basse', 'Borne haute', 'Remarque'],
    rows: rated.map((r) => [
      r.label,
      r.group === 'with' ? args.withLabel : args.withoutLabel,
      r.k,
      r.n,
      r.rate === null ? null : Math.round(r.rate * 1000) / 1000,
      r.low === null ? null : Math.round(r.low * 1000) / 1000,
      r.high === null ? null : Math.round(r.high * 1000) / 1000,
      r.small ? 'Trop peu de données pour conclure' : '',
    ]),
    height,
    margins,
    insufficient: rated.length > 0 && rated.every((r) => r.small),
    summary: `${labels.length} cultures comparées entre nids protégés et sans intervention.`,
    options: (p, width) => {
      const left = leftMargin(labels, width);
      return {
      ...baseOptions(p, width, { height, margins: { ...margins, left } }),
      x: { label: 'Taux de succès, avec marge d’incertitude', domain: [0, 1], tickFormat: (d: number) => `${Math.round(d * 100)} %`, grid: true, ticks: 5 },
      y: { label: null, domain: labels, padding: 0.3, tickFormat: yTickFormat(left) },
      marks: [
        Plot.ruleX([0], { stroke: p.grid }),
        ...(['with', 'without'] as const).flatMap((g) => {
          const data = rated.filter((r) => r.group === g && r.rate !== null);
          const color = g === 'with' ? p.primary : p.series[2]!;
          const symbol = g === 'with' ? 'circle' : 'square';
          return [
            Plot.ruleY(
              data.filter((r) => !r.small),
              { y: 'label', x1: 'low', x2: 'high', stroke: p.muted, strokeWidth: 1.5, dy: DY[g] },
            ),
            Plot.dot(
              data.filter((r) => !r.small),
              { y: 'label', x: 'rate', symbol, r: 4, fill: color, stroke: p.surface, dy: DY[g], tip: true, title: (r: (typeof rated)[number]) => `${r.label}\n${g === 'with' ? args.withLabel : args.withoutLabel} : ${pct(r.rate)} (n = ${r.n})` },
            ),
            Plot.dot(
              data.filter((r) => r.small),
              { y: 'label', x: 'rate', symbol, r: 4, fill: 'none', stroke: p.weak, strokeWidth: 1.5, dy: DY[g] },
            ),
            Plot.text(data, {
              y: 'label',
              x: (r: (typeof rated)[number]) => r.high ?? r.rate ?? 0,
              dx: 10,
              dy: DY[g],
              text: (r: (typeof rated)[number]) => (r.small ? `Trop peu de données (${r.n}) pour conclure` : `${pct(r.rate)} (n = ${r.n})`),
              textAnchor: 'start',
              fill: (r: (typeof rated)[number]) => (r.small ? p.weak : p.text),
            }),
          ];
        }),
        ...legendMarks(
          [
            { label: args.withLabel, color: p.primary, symbol: 'circle' },
            { label: args.withoutLabel, color: p.series[2]!, symbol: 'square' },
          ],
          p,
          left,
          margins.top,
        ),
      ],
      };
    },
  };
}
