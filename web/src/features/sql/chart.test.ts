import { describe, expect, it } from 'vitest';
import { LIGHT } from '../../lib/opendata/plot.svelte';
import { categories, colorRange, defaultAxes, isNumericColumn, toData, type ChartSpec } from './chart';

const columns = ['species', 'n', 'day'];
const rows = [
  ['pygargus', 3, '2026-06-01'],
  ['cyaneus', 5, '2026-06-02'],
];

describe('chart helpers', () => {
  it('detects numeric columns', () => {
    expect(isNumericColumn(rows, 1)).toBe(true);
    expect(isNumericColumn(rows, 0)).toBe(false);
  });

  it('picks the first numeric column as y', () => {
    expect(defaultAxes(columns, rows)).toEqual({ x: 'species', y: 'n', color: '' });
  });

  it('parses ISO dates on x', () => {
    const spec: ChartSpec = { kind: 'line', columns, rows, x: 'day', y: 'n', color: '' };
    const { data, xKind } = toData(spec);
    expect(xKind).toBe('date');
    expect(data[0]!.day).toBeInstanceOf(Date);
  });

  it('colours species with the brand palette', () => {
    const spec: ChartSpec = { kind: 'bar', columns, rows, x: 'day', y: 'n', color: 'species' };
    const cats = categories(spec);
    expect(cats).toEqual(['pygargus', 'cyaneus']);
    expect(colorRange(cats, LIGHT)).toEqual([LIGHT.species.pygargus, LIGHT.species.cyaneus]);
    expect(colorRange(['a', 'b'], LIGHT)).toEqual([LIGHT.series[0], LIGHT.series[1]]);
  });
});
