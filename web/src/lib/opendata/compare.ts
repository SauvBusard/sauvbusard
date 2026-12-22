import { baselineOf, disjoint, effortIndex, MIN_N, relativeChange, studentFromMoments, wilson } from './stats';

export interface NestYear {
  year: number;
  nests: number;
  successes: number;
  finished: number;
  s: number;
  q: number;
  fledged: number;
}

export interface EffortYear {
  year: number;
  k: number;
  days: number;
}

export interface Indicator {
  value: number | null;
  baseline: number | null;
  change: number | null;
  points: boolean;
  disjoint: boolean;
  years: number[];
}

export interface ZoneComparison {
  nests: Indicator;
  rate: Indicator;
  productivity: Indicator;
  fledged: Indicator;
  effort: Indicator;
}

const none = (points = false): Indicator => ({ value: null, baseline: null, change: null, points, disjoint: false, years: [] });

function build(values: Map<number, number>, year: number, points: boolean, isDisjoint = false): Indicator {
  const value = values.get(year) ?? null;
  const base = baselineOf(values, year);
  const change = value === null || base.mean === null ? null : points ? value - base.mean : relativeChange(value, base.mean);
  return { value, baseline: base.mean, change, points, disjoint: isDisjoint, years: base.years };
}

export function compareZone(nests: NestYear[], effort: EffortYear[], year: number): ZoneComparison {
  const prev = nests.filter((r) => r.year < year && r.year >= year - 3);
  const cur = nests.find((r) => r.year === year);
  const sum = (key: 'successes' | 'finished' | 's' | 'q') => prev.reduce((a, r) => a + r[key], 0);

  const counts = new Map(nests.map((r) => [r.year, r.nests]));
  const fledged = new Map(nests.map((r) => [r.year, r.fledged]));
  const rates = new Map(nests.filter((r) => r.finished > 0).map((r) => [r.year, r.successes / r.finished]));
  const prods = new Map(nests.filter((r) => r.finished > 0).map((r) => [r.year, r.s / r.finished]));

  let rateDisjoint = false;
  let prodDisjoint = false;
  if (cur && cur.finished >= MIN_N && sum('finished') >= MIN_N) {
    rateDisjoint = disjoint(wilson(cur.successes, cur.finished), wilson(sum('successes'), sum('finished')));
  }
  if (cur && cur.finished >= MIN_N && sum('finished') >= MIN_N) {
    prodDisjoint = disjoint(studentFromMoments(cur.finished, cur.s, cur.q), studentFromMoments(sum('finished'), sum('s'), sum('q')));
  }

  const idx = new Map(effort.filter((r) => r.days > 0).map((r) => [r.year, (r.k / r.days) * 100]));
  const curE = effort.find((r) => r.year === year);
  const prevE = effort.filter((r) => r.year < year && r.year >= year - 3);
  const pk = prevE.reduce((a, r) => a + r.k, 0);
  const pd = prevE.reduce((a, r) => a + r.days, 0);
  let effortDisjoint = false;
  if (curE && curE.k >= MIN_N && pk >= MIN_N && pd > 0) effortDisjoint = disjoint(effortIndex(curE.k, curE.days), effortIndex(pk, pd));

  return {
    nests: build(counts, year, false),
    rate: build(rates, year, true, rateDisjoint),
    productivity: build(prods, year, false, prodDisjoint),
    fledged: build(fledged, year, false),
    effort: effort.length ? build(idx, year, false, effortDisjoint) : none(),
  };
}

export function toneOf(change: number | null): number {
  if (change === null) return 2;
  if (change <= -0.25) return 0;
  if (change < -0.05) return 1;
  if (change <= 0.05) return 2;
  if (change < 0.25) return 3;
  return 4;
}
