import * as Plot from '@observablehq/plot';

export interface SerieRow {
  serie: string;
  wk: number;
  n: number;
}

const PALETTE = ['#374151', '#d97706', '#0f766e', '#b91c1c', '#6d28d9', '#a16207'];

export function weeklyLines(rows: SerieRow[]): Plot.PlotOptions | null {
  if (rows.length === 0) return null;
  const domain = [...new Set(rows.map((r) => r.serie))];
  return {
    height: 320,
    marginRight: 110,
    x: { label: 'Semaine ISO', tickFormat: 'd', grid: true },
    y: { label: 'Effectif', grid: true, nice: true },
    color: { domain, range: PALETTE.slice(0, domain.length) },
    marks: [
      Plot.ruleY([0]),
      Plot.lineY(rows, { x: 'wk', y: 'n', stroke: 'serie', strokeWidth: 2, tip: true }),
      Plot.dot(rows, { x: 'wk', y: 'n', fill: 'serie', r: 3 }),
      Plot.text(rows, Plot.selectLast({ x: 'wk', y: 'n', z: 'serie', text: 'serie', fill: 'serie', dx: 8, textAnchor: 'start' })),
    ],
  };
}

export type ChartKind = 'bar' | 'line' | 'dot';

export function quickChart(rows: Record<string, unknown>[], kind: ChartKind, x: string, y: string): Plot.PlotOptions | null {
  if (rows.length === 0 || !x || !y) return null;
  const data = rows.slice(0, 2000);
  const numeric = (key: string) => data.every((r) => r[key] === null || typeof r[key] === 'number');
  const xNumeric = numeric(x);
  const xValue = (r: Record<string, unknown>) => (xNumeric ? r[x] : String(r[x]));
  const mark =
    kind === 'bar'
      ? Plot.barY(data, { x: xValue, y: (r) => Number(r[y]), fill: '#1f77b4', tip: true })
      : kind === 'line'
        ? Plot.lineY(data, { x: xValue, y: (r) => Number(r[y]), stroke: '#1f77b4', strokeWidth: 2, tip: true })
        : Plot.dot(data, { x: xValue, y: (r) => Number(r[y]), fill: '#1f77b4', tip: true });
  return {
    height: 340,
    marginBottom: 50,
    x: { label: x, ...(kind === 'bar' || !xNumeric ? { type: 'band' as const } : {}), tickRotate: data.length > 12 ? -40 : 0 },
    y: { label: y, grid: true, nice: true },
    marks: [Plot.ruleY([0]), mark],
  };
}

export function habitatChart(rows: { label: string; rate: number | null; low: number | null; high: number | null; n: number }[]): Plot.PlotOptions | null {
  const data = rows.filter((r) => r.rate !== null);
  if (data.length === 0) return null;
  return {
    height: Math.max(180, 40 * data.length + 60),
    marginLeft: 170,
    marginBottom: 50,
    x: { label: 'Taux de succès (intervalle de Wilson 95 %)', domain: [0, 1], tickFormat: (d: number) => `${Math.round(d * 100)} %`, grid: true },
    y: { label: null, domain: data.map((r) => r.label) },
    marks: [
      Plot.ruleX([0]),
      Plot.ruleY(data, { y: 'label', x1: 'low', x2: 'high', stroke: '#6b7280', strokeWidth: 2 }),
      Plot.dot(data, { y: 'label', x: 'rate', fill: '#1f77b4', r: 5, tip: true, title: (r) => `${r.label}\n${Math.round((r.rate ?? 0) * 100)} % sur ${r.n} nid(s)` }),
    ],
  };
}
