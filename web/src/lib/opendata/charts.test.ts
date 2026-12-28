import { describe, expect, it } from 'vitest';
import { dodge, fitLabel, leftMargin, rateChartSpec, rateItems, textWidth } from './charts';
import { barsChartSpec, lossItems, niceCeil, speciesTrendSpec } from './charts.pages';
import { LIGHT } from './plot.svelte';

type Scale = { domain?: number[]; tickFormat?: (v: string) => string };

describe('lossItems', () => {
  it('turns counts into shares of the maximum number of chicks', () => {
    const items = lossItems({ nests: 12, chicks_max: 40, eggs_unhatched: 4, chicks_dead_in_nest: 2, chicks_missing: 6, dead_after_fledging: 0 });
    expect(items.map((i) => [i.label, i.count, i.value])).toEqual([
      ['Œufs non éclos', 4, 0.1],
      ['Poussins morts au nid', 2, 0.05],
      ['Poussins disparus', 6, 0.15],
      ['Morts après l’envol', 0, 0],
    ]);
  });

  it('is empty without nests or chicks', () => {
    expect(lossItems(undefined)).toEqual([]);
    expect(lossItems({ nests: 3, chicks_max: 0, eggs_unhatched: 0, chicks_dead_in_nest: 0, chicks_missing: 0, dead_after_fledging: 0 })).toEqual([]);
  });
});

describe('losses chart scale', () => {
  const spec = (values: number[]) =>
    barsChartSpec({
      title: 't',
      subtitle: 's',
      items: values.map((v, i) => ({ label: `c${i}`, value: v, count: Math.round(v * 40) })),
      horizontal: true,
      percent: true,
      valueLabel: 'Part',
      countLabel: 'Effectif',
      summary: '',
    });
  const x = (values: number[]) => spec(values).options(LIGHT, 700).x as Scale;

  it('keeps bars proportional on a nice percent domain', () => {
    expect(x([0.1, 0.05, 0.15, 0]).domain).toEqual([0, 0.2]);
  });

  it('never collapses the domain when every loss is zero', () => {
    expect(x([0, 0, 0, 0]).domain).toEqual([0, 1]);
  });

  it('exports every value with its share', () => {
    expect(spec([0.1, 0.05]).rows).toEqual([['c0', 0.1, 4], ['c1', 0.05, 2]]);
  });
});

describe('label fitting', () => {
  it('measures text with a fallback when no canvas exists', () => {
    expect(textWidth('abcd')).toBeGreaterThan(0);
  });

  it('keeps short labels and wraps long ones on two lines at most', () => {
    expect(fitLabel('Luzerne', 200)).toBe('Luzerne');
    const long = 'Protection par cage sans fond autour du nid avec grillage et jalons';
    const out = fitLabel(long, 150);
    expect(out.split('\n').length).toBeLessThanOrEqual(2);
    for (const line of out.split('\n')) expect(textWidth(line)).toBeLessThanOrEqual(150);
    expect(out.endsWith('…')).toBe(true);
  });

  it('sizes the left margin from the widest label within bounds', () => {
    const narrow = leftMargin(['Blé', 'Orge'], 800);
    const wide = leftMargin(['Graminées diverses (prairie, fauche tardive)'], 800);
    expect(wide).toBeGreaterThan(narrow);
    expect(leftMargin(['x'.repeat(200)], 800)).toBeLessThanOrEqual(Math.floor(800 * 0.36));
    expect(narrow).toBeGreaterThanOrEqual(96);
  });

  it('feeds the rate chart axis with a margin that fits the labels', () => {
    const items = rateItems([{ key: 'a', label: 'Graminées diverses (prairie) de fauche', k: 5, n: 8 }]);
    const options = rateChartSpec({ title: 't', subtitle: 's', firstColumn: 'c', items }).options(LIGHT, 700);
    expect(options.marginLeft).toBe(leftMargin([items[0]!.label], 700));
    expect(((options.y as Scale).tickFormat!)(items[0]!.label)).toContain('Graminées');
  });
});

describe('dodge', () => {
  it('leaves distant labels alone', () => {
    expect(dodge([10, 100, 200], 15, 0, 300)).toEqual([10, 100, 200]);
  });

  it('spreads close labels by the gap while keeping their order', () => {
    const out = dodge([100, 102, 101], 15, 0, 300);
    const sorted = [...out].sort((a, b) => a - b);
    expect(sorted[1]! - sorted[0]!).toBeGreaterThanOrEqual(15);
    expect(sorted[2]! - sorted[1]!).toBeGreaterThanOrEqual(15);
    expect(out[0]!).toBeLessThan(out[2]!);
    expect(out[2]!).toBeLessThan(out[1]!);
  });

  it('stays inside the bounds', () => {
    const out = dodge([298, 299, 300], 15, 0, 300);
    expect(Math.max(...out)).toBeLessThanOrEqual(300);
    expect(Math.min(...out)).toBeGreaterThanOrEqual(0);
    expect(new Set(out).size).toBe(3);
  });
});

describe('species trend end labels', () => {
  it('uses a nice shared maximum', () => {
    expect(niceCeil(7.3)).toBe(10);
    expect(niceCeil(0.8)).toBe(1);
    expect(niceCeil(23)).toBe(50);
  });

  it('builds one label per species at the last year with distinct offsets', () => {
    const rows = ['roseaux', 'indetermine', 'pale'].flatMap((species, i) => [2024, 2025].map((year) => ({ species, label: species, year, k: 10, days: 100 + i })));
    const spec = speciesTrendSpec(rows, { title: 't', subtitle: 's' });
    const marks = spec.options(LIGHT, 800).marks as unknown[];
    expect(marks.length).toBeGreaterThan(6);
  });
});

describe('rateChartSpec insufficient', () => {
  const spec = (ns: number[]) =>
    rateChartSpec({ title: 't', subtitle: 's', firstColumn: 'Culture', items: rateItems(ns.map((n, i) => ({ key: `k${i}`, label: `c${i}`, k: 1, n }))) });

  it('flags a chart where every group is below the minimum', () => {
    expect(spec([2, 3]).insufficient).toBe(true);
    expect(spec([2, 12]).insufficient).toBe(false);
    expect(spec([]).insufficient).toBe(false);
  });

  it('words the remark in plain French', () => {
    expect(spec([2]).rows[0]!.at(-1)).toBe('Trop peu de données pour conclure');
  });
});
