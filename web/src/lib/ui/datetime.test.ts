import { describe, expect, it } from 'vitest';
import {
  addDays,
  addMonths,
  clampDate,
  formatDate,
  isValidTime,
  longDate,
  maskDate,
  maskTime,
  monthGrid,
  monthTitle,
  parseDate,
  parseTime,
  startOfWeek,
  weekdayIndex,
} from './datetime';

describe('dates', () => {
  it('formats ISO as jj/mm/aaaa', () => {
    expect(formatDate('2026-06-04')).toBe('04/06/2026');
    expect(formatDate('')).toBe('');
    expect(formatDate('2026-02-30')).toBe('');
  });

  it('parses the usual French forms and ISO', () => {
    expect(parseDate('04/06/2026')).toBe('2026-06-04');
    expect(parseDate('4/6/2026')).toBe('2026-06-04');
    expect(parseDate('04-06-2026')).toBe('2026-06-04');
    expect(parseDate('04.06.2026')).toBe('2026-06-04');
    expect(parseDate('04062026')).toBe('2026-06-04');
    expect(parseDate(' 2026-06-04 ')).toBe('2026-06-04');
  });

  it('rejects impossible or incomplete dates', () => {
    expect(parseDate('31/04/2026')).toBeNull();
    expect(parseDate('29/02/2025')).toBeNull();
    expect(parseDate('29/02/2024')).toBe('2024-02-29');
    expect(parseDate('04/13/2026')).toBeNull();
    expect(parseDate('04/06/26')).toBeNull();
    expect(parseDate('')).toBeNull();
  });

  it('masks while typing', () => {
    expect(maskDate('0')).toBe('0');
    expect(maskDate('040')).toBe('04/0');
    expect(maskDate('04062')).toBe('04/06/2');
    expect(maskDate('04/06/2026999')).toBe('04/06/2026');
    expect(maskDate('ab04')).toBe('04');
    expect(maskDate('04/')).toBe('04/');
    expect(maskDate('4/6/2026')).toBe('4/6/2026');
    expect(maskDate('4/6')).toBe('4/6');
    expect(maskDate('04/062')).toBe('04/06/2');
    expect(maskDate('2026-12-21')).toBe('21/12/2026');
    expect(maskDate('2026-12')).toBe('2026-12');
  });

  it('adds days and months with clamping', () => {
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
    expect(addDays('2026-03-01', -1)).toBe('2026-02-28');
    expect(addMonths('2026-01-31', 1)).toBe('2026-02-28');
    expect(addMonths('2026-01-15', -1)).toBe('2025-12-15');
    expect(addMonths('2026-01-15', 12)).toBe('2027-01-15');
  });

  it('starts the week on Monday', () => {
    expect(weekdayIndex('2026-12-21')).toBe(0);
    expect(weekdayIndex('2026-12-27')).toBe(6);
    expect(startOfWeek('2026-12-23')).toBe('2026-12-21');
  });

  it('builds a six-week month grid starting on Monday', () => {
    const grid = monthGrid(2026, 2);
    expect(grid).toHaveLength(6);
    expect(grid.every((w) => w.length === 7)).toBe(true);
    expect(grid[0]![0]!.iso).toBe('2026-01-26');
    expect(grid[0]![6]!.iso).toBe('2026-02-01');
    expect(grid[0]![0]!.inMonth).toBe(false);
    expect(grid[0]![6]!.inMonth).toBe(true);
    expect(grid.flat().filter((c) => c.inMonth)).toHaveLength(28);
  });

  it('names months and days in French', () => {
    expect(monthTitle('2026-08-14')).toBe('août 2026');
    expect(longDate('2026-12-21')).toBe('lundi 21 décembre 2026');
    expect(longDate('2026-12-01')).toBe('mardi 1er décembre 2026');
  });

  it('clamps to bounds', () => {
    expect(clampDate('2026-06-10', '2026-06-12', '2026-06-20')).toBe('2026-06-12');
    expect(clampDate('2026-06-30', '2026-06-12', '2026-06-20')).toBe('2026-06-20');
    expect(clampDate('2026-06-15', undefined, undefined)).toBe('2026-06-15');
  });
});

describe('times', () => {
  it('parses 24 h forms', () => {
    expect(parseTime('09:32')).toBe('09:32');
    expect(parseTime('9:32')).toBe('09:32');
    expect(parseTime('9h')).toBe('09:00');
    expect(parseTime('9h30')).toBe('09:30');
    expect(parseTime('0932')).toBe('09:32');
    expect(parseTime('932')).toBe('09:32');
    expect(parseTime('9')).toBe('09:00');
    expect(parseTime('23:59')).toBe('23:59');
  });

  it('rejects invalid times', () => {
    expect(parseTime('24:00')).toBeNull();
    expect(parseTime('12:60')).toBeNull();
    expect(parseTime('9h5')).toBeNull();
    expect(parseTime('abc')).toBeNull();
    expect(parseTime('09:32 PM')).toBeNull();
    expect(parseTime('')).toBeNull();
  });

  it('masks while typing', () => {
    expect(maskTime('0')).toBe('0');
    expect(maskTime('09')).toBe('09');
    expect(maskTime('093')).toBe('09:3');
    expect(maskTime('09:32')).toBe('09:32');
    expect(maskTime('093299')).toBe('09:32');
    expect(maskTime('930')).toBe('9:30');
    expect(maskTime('9h')).toBe('9:');
    expect(maskTime('9h30')).toBe('9:30');
  });

  it('validates stored values', () => {
    expect(isValidTime('09:32')).toBe(true);
    expect(isValidTime('9:32')).toBe(false);
    expect(isValidTime('25:00')).toBe(false);
  });
});
