import * as Plot from '@observablehq/plot';
import { baseOptions, dodge, leftMargin, pct, yTickFormat, type ChartSpec } from './charts';
import { speciesFill } from './plot.svelte';
import { effortIndex, MIN_N, type Mean } from './stats';
import { formatInt, formatNumber } from '../ui/format';

const round3 = (v: number | null) => (v === null ? null : Math.round(v * 1000) / 1000);

export interface MeanItem {
  label: string;
  group: 'all' | 'ok';
  m: Mean;
}

export function meanChartSpec(args: { title: string; subtitle: string; items: MeanItem[]; allLabel: string; okLabel: string }): ChartSpec {
  const labels = [...new Set(args.items.map((i) => i.label))];
  const height = Math.max(150, 52 * labels.length + 70);
  const margins = { top: 28, right: 150, bottom: 40, left: 160 };
  const DY = { all: -8, ok: 8 } as const;
  const max = Math.max(1, ...args.items.map((i) => i.m.high ?? i.m.mean ?? 0));
  const text = (i: MeanItem) => (i.m.mean === null ? '' : i.m.n < MIN_N ? `${formatNumber(i.m.mean, 2)} · trop peu de données (${i.m.n}) pour conclure` : `${formatNumber(i.m.mean, 2)} (n = ${i.m.n})`);
  return {
    title: args.title,
    subtitle: args.subtitle,
    columns: ['Espèce', 'Population', 'Moyenne de jeunes à l’envol', 'Borne basse', 'Borne haute', 'Nids (n)', 'Remarque'],
    rows: args.items.map((i) => [i.label, i.group === 'all' ? args.allLabel : args.okLabel, round3(i.m.mean), round3(i.m.low), round3(i.m.high), i.m.n, i.m.n < MIN_N ? 'Trop peu de données pour conclure' : '']),
    height,
    margins,
    summary: `${labels.length} espèces, jeunes à l’envol par nid.`,
    options: (p, width) => ({
      ...baseOptions(p, width, { height, margins }),
      x: { label: 'Jeunes à l’envol par nid, intervalle de Student à 95 %', domain: [0, Math.ceil(max)], grid: true },
      y: { label: null, domain: labels, padding: 0.3 },
      marks: [
        Plot.ruleX([0], { stroke: p.grid }),
        ...(['all', 'ok'] as const).flatMap((g) => {
          const data = args.items.filter((i) => i.group === g && i.m.mean !== null);
          const big = data.filter((i) => i.m.n >= MIN_N && i.m.low !== null);
          const small = data.filter((i) => i.m.n < MIN_N);
          const color = g === 'all' ? p.primary : p.series[2]!;
          const symbol = g === 'all' ? 'circle' : 'square';
          return [
            Plot.ruleY(big, { y: 'label', x1: (i: MeanItem) => i.m.low!, x2: (i: MeanItem) => i.m.high!, stroke: p.muted, strokeWidth: 1.5, dy: DY[g] }),
            Plot.dot(big, { y: 'label', x: (i: MeanItem) => i.m.mean!, symbol, r: 4, fill: color, stroke: p.surface, dy: DY[g] }),
            Plot.dot(small, { y: 'label', x: (i: MeanItem) => i.m.mean!, symbol, r: 4, fill: 'none', stroke: p.weak, strokeWidth: 1.5, dy: DY[g] }),
            Plot.text(data, { y: 'label', x: (i: MeanItem) => i.m.high ?? i.m.mean!, dx: 10, dy: DY[g], text, textAnchor: 'start', fill: (i: MeanItem) => (i.m.n < MIN_N ? p.weak : p.text) }),
          ];
        }),
        Plot.text([`● ${args.allLabel}`], { frameAnchor: 'top-left', dx: -margins.left + 6, dy: -22, fill: p.primary, fontWeight: 600 }),
        Plot.text([`■ ${args.okLabel}`], { frameAnchor: 'top-left', dx: -margins.left + 170, dy: -22, fill: p.series[2], fontWeight: 600 }),
      ],
    }),
  };
}

export interface BarItem {
  label: string;
  value: number;
  count?: number;
  tick?: string;
}

export function barsChartSpec(args: { title: string; subtitle: string; items: BarItem[]; horizontal: boolean; valueLabel: string; percent?: boolean; xLabel?: string; countLabel?: string; summary: string }): ChartSpec {
  const labels = args.items.map((i) => i.label);
  const height = args.horizontal ? Math.max(140, 40 * args.items.length + 60) : 260;
  const margins = args.horizontal ? { top: 8, right: 120, bottom: 40, left: 230 } : { top: 30, right: 16, bottom: 44, left: 56 };
  const fmt = (i: BarItem) => (args.percent ? `${pct(i.value, 1)}${i.count === undefined ? '' : ` (${formatInt(i.count)})`}` : formatInt(i.value));
  const top = Math.max(0, ...args.items.map((i) => i.value));
  const share = top > 0 ? Math.min(1, Math.ceil(top * 10) / 10) : args.percent ? 1 : 0;
  return {
    title: args.title,
    subtitle: args.subtitle,
    columns: [args.xLabel ?? 'Catégorie', args.valueLabel, ...(args.countLabel ? [args.countLabel] : [])],
    rows: args.items.map((i) => [i.label, args.percent ? Math.round(i.value * 1000) / 1000 : i.value, ...(args.countLabel ? [i.count ?? null] : [])]),
    height,
    margins,
    summary: args.summary,
    options: (p, width) => {
      const left = args.horizontal ? leftMargin(labels, width) : margins.left;
      return {
        ...baseOptions(p, width, { height, margins: { ...margins, left } }),
        ...(args.horizontal
          ? {
              x: { label: args.valueLabel, grid: true, ...(args.percent ? { domain: [0, share], tickFormat: (d: number) => `${Math.round(d * 100)} %` } : {}) },
              y: { label: null, domain: labels, padding: 0.35, tickFormat: yTickFormat(left) },
              marks: [
                Plot.ruleX([0], { stroke: p.grid }),
                Plot.barX(args.items, { y: 'label', x: 'value', fill: p.primary, tip: true, title: (i: BarItem) => `${i.label}\n${fmt(i)}` }),
                Plot.text(args.items, { y: 'label', x: 'value', dx: 6, text: fmt, textAnchor: 'start', fill: p.text }),
              ],
            }
          : {
              x: { label: args.xLabel ?? null, type: 'band' as const, domain: labels, padding: 0.2, tickFormat: (l: string) => args.items.find((i) => i.label === l)?.tick ?? l },
              y: { label: args.valueLabel, grid: true, nice: true, tickFormat: args.percent ? (d: number) => `${Math.round(d * 100)} %` : undefined },
              marks: [
                Plot.ruleY([0], { stroke: p.grid }),
                Plot.barY(args.items, { x: 'label', y: 'value', fill: p.primary, tip: true }),
                Plot.text(args.items, { x: 'label', y: 'value', dy: -8, text: fmt, fill: p.text }),
              ],
            }),
      };
    },
  };
}

export interface Losses {
  nests: number;
  chicks_max: number;
  eggs_unhatched: number;
  chicks_dead_in_nest: number;
  chicks_missing: number;
  dead_after_fledging: number;
}

export function lossItems(l: Losses | undefined): BarItem[] {
  const max = Number(l?.chicks_max ?? 0);
  if (!l || !(l.nests > 0) || !(max > 0)) return [];
  const entries: [string, number][] = [
    ['Œufs non éclos', Number(l.eggs_unhatched)],
    ['Poussins morts au nid', Number(l.chicks_dead_in_nest)],
    ['Poussins disparus', Number(l.chicks_missing)],
    ['Morts après l’envol', Number(l.dead_after_fledging)],
  ];
  return entries.map(([label, count]) => ({ label, value: count / max, count }));
}

export interface LineRow {
  serie: string;
  x: number;
  y: number;
}

const MONTHS = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

export function monthlyChartSpec(rows: LineRow[], args: { title: string; subtitle: string; colors: Record<string, string>; yLabel: string }): ChartSpec {
  const series = [...new Set(rows.map((r) => r.serie))];
  const months = [...new Set(rows.map((r) => r.x))].sort((a, b) => a - b);
  const lo = Math.min(3, ...months);
  const hi = Math.max(9, ...months);
  const height = 280;
  const margins = { top: 30, right: 60, bottom: 40, left: 48 };
  const SYMBOLS = ['circle', 'square', 'triangle', 'diamond', 'cross'] as const;
  return {
    title: args.title,
    subtitle: args.subtitle,
    columns: ['Mois', ...series],
    rows: months.map((m) => [MONTHS[m - 1]!, ...series.map((s) => rows.find((r) => r.serie === s && r.x === m)?.y ?? 0)]),
    height,
    margins,
    summary: `${series.length} saisons, jours-observateur par mois.`,
    options: (p, width) => ({
      ...baseOptions(p, width, { height, margins }),
      x: { label: null, domain: [lo - 0.5, hi + 0.5], tickFormat: (d: number) => MONTHS[d - 1] ?? '', ticks: hi - lo + 1 },
      y: { label: args.yLabel, grid: true, nice: true, tickFormat: (d: number) => formatInt(d) },
      marks: [
        Plot.ruleY([0], { stroke: p.grid }),
        ...series.flatMap((s, i) => {
          const data = rows.filter((r) => r.serie === s);
          const c = args.colors[s] ?? p.series[0]!;
          return [
            Plot.lineY(data, { x: 'x', y: 'y', stroke: c, strokeWidth: 2 }),
            Plot.dot(data, { x: 'x', y: 'y', stroke: c, fill: p.surface, symbol: SYMBOLS[i % 5], r: 3, strokeWidth: 1.5, tip: true, title: (r: LineRow) => `${s} · ${MONTHS[r.x - 1]} : ${formatInt(r.y)} jours-observateur` }),
            Plot.text(data, Plot.selectLast({ x: 'x', y: 'y', text: () => s, fill: c, dx: 8, textAnchor: 'start', fontWeight: 600 })),
          ];
        }),
      ],
    }),
  };
}

export interface EffortRow {
  year: number;
  dep: string;
  label: string;
  k: number;
  days: number;
}

export function effortIndexSpec(rows: EffortRow[], args: { title: string; subtitle: string }): ChartSpec {
  const data = rows.map((r) => ({ ...r, e: effortIndex(r.k, r.days), x: String(r.year), small: r.k < MIN_N }));
  const years = [...new Set(rows.map((r) => String(r.year)))].sort();
  const deps = [...new Set(rows.map((r) => r.label))];
  const height = 320;
  const margins = { top: 48, right: 16, bottom: 40, left: 56 };
  const solid = data.filter((d) => !d.small && d.e.value !== null);
  const weak = data.filter((d) => d.small && d.e.value !== null);
  return {
    title: args.title,
    subtitle: args.subtitle,
    columns: ['Département', 'Saison', 'Observations', 'Jours-observateur', 'Observations pour 100 jours-observateur', 'Borne basse', 'Borne haute', 'Remarque'],
    rows: data.map((d) => [d.label, String(d.year), d.k, d.days, d.e.value === null ? null : Math.round(d.e.value * 100) / 100, d.e.low === null ? null : Math.round(d.e.low * 100) / 100, d.e.high === null ? null : Math.round(d.e.high * 100) / 100, d.small ? 'Trop peu de données pour conclure' : '']),
    height,
    margins,
    summary: `${deps.length} départements, ${years.length} saisons, observations pour 100 jours-observateur.`,
    options: (p, width) => ({
      ...baseOptions(p, width, { height, margins }),
      fx: { label: null, domain: deps },
      x: { label: null, type: 'point' as const, domain: years, padding: 0.5 },
      y: { label: 'Observations pour 100 jours-observateur', grid: true, nice: true, zero: true },
      marks: [
        Plot.ruleY([0], { stroke: p.grid }),
        Plot.ruleX(solid, { fx: 'label', x: 'x', y1: (d: (typeof data)[number]) => d.e.low!, y2: (d: (typeof data)[number]) => d.e.high!, stroke: p.muted, strokeWidth: 1.5 }),
        Plot.dot(solid, { fx: 'label', x: 'x', y: (d: (typeof data)[number]) => d.e.value!, fill: p.primary, r: 3.5, stroke: p.surface, tip: true, title: (d: (typeof data)[number]) => `${d.label} ${d.year}\n${formatNumber(d.e.value, 1)} (n = ${d.k} observations, ${d.days} jours)` }),
        Plot.dot(weak, { fx: 'label', x: 'x', y: (d: (typeof data)[number]) => d.e.value!, fill: 'none', stroke: p.weak, r: 3.5, strokeWidth: 1.5 }),
        Plot.frame({ stroke: p.grid }),
      ],
    }),
  };
}

export function niceCeil(v: number): number {
  const exp = Math.pow(10, Math.floor(Math.log10(v)));
  const m = v / exp;
  return (m <= 1 ? 1 : m <= 2 ? 2 : m <= 5 ? 5 : 10) * exp;
}

export interface TrendRow {
  species: string;
  label: string;
  year: number;
  k: number;
  days: number;
}

export function speciesTrendSpec(rows: TrendRow[], args: { title: string; subtitle: string }): ChartSpec {
  const data = rows.map((r) => ({ ...r, e: effortIndex(r.k, r.days) }));
  const species = [...new Set(rows.map((r) => r.species))];
  const years = [...new Set(rows.map((r) => String(r.year)))].sort();
  const height = 300;
  const margins = { top: 30, right: 150, bottom: 40, left: 56 };
  const SYMBOLS = ['circle', 'square', 'triangle', 'diamond', 'cross', 'star'] as const;
  return {
    title: args.title,
    subtitle: args.subtitle,
    columns: ['Espèce', 'Saison', 'Observations', 'Jours-observateur', 'Observations pour 100 jours-observateur', 'Borne basse', 'Borne haute'],
    rows: data.map((d) => [d.label, String(d.year), d.k, d.days, d.e.value === null ? null : Math.round(d.e.value * 100) / 100, d.e.low === null ? null : Math.round(d.e.low * 100) / 100, d.e.high === null ? null : Math.round(d.e.high * 100) / 100]),
    height,
    margins,
    summary: `${species.length} espèces, indice d’abondance corrigé de l’effort par saison.`,
    options: (p, width) => {
      const series = species.map((s) => ({ s, d: data.filter((r) => r.species === s && r.e.value !== null).map((r) => ({ ...r, x: String(r.year), v: r.e.value! })) }));
      const top = niceCeil(Math.max(1, ...series.flatMap(({ d }) => d.map((r) => r.v))));
      const inner = height - margins.top - margins.bottom;
      const toPx = (v: number) => inner - (v / top) * inner;
      const ends = series.filter(({ d }) => d.length).map(({ s, d }) => ({ s, last: d.reduce((a, b) => (b.year > a.year ? b : a)) }));
      const placed = dodge(ends.map(({ last }) => toPx(last.v)), 15, 0, inner);
      const shift = new Map(ends.map(({ s, last }, i) => [s, placed[i]! - toPx(last.v)]));
      return {
        ...baseOptions(p, width, { height, margins }),
        x: { label: null, type: 'point' as const, domain: years, padding: 0.4 },
        y: { label: 'Observations pour 100 jours-observateur', grid: true, domain: [0, top], ticks: 6 },
        marks: [
          Plot.ruleY([0], { stroke: p.grid }),
          ...series.flatMap(({ s, d }, i) => {
            const color = speciesFill(p, s);
            const lastYear = d.length ? Math.max(...d.map((r) => r.year)) : 0;
            return [
              Plot.lineY(d, { x: 'x', y: 'v', stroke: color, strokeWidth: 2 }),
              Plot.dot(d, { x: 'x', y: 'v', stroke: color, fill: p.surface, symbol: SYMBOLS[i % 6], r: 3.5, strokeWidth: 1.5, tip: true, title: (r: (typeof d)[number]) => `${r.label} ${r.year}\n${formatNumber(r.v, 1)} (n = ${r.k})` }),
              Plot.text(
                d.filter((r) => r.year === lastYear),
                { x: 'x', y: 'v', text: () => d[0]?.label ?? s, fill: color, dx: 10, dy: shift.get(s) ?? 0, textAnchor: 'start', fontWeight: 600 },
              ),
            ];
          }),
        ],
      };
    },
  };
}
