import { describe, expect, it } from 'vitest';
import { formatBytes, formatDate, formatDateTime, formatInt, formatPercent, formatUnit, frenchPunctuation, NBSP, NNBSP } from './format';

describe('French formatting', () => {
  it('groups thousands with a narrow no-break space', () => {
    expect(formatInt(12345)).toBe(`12${NNBSP}345`);
    expect(formatInt(null)).toBe('–');
  });

  it('uses a decimal comma and a no-break space before units', () => {
    expect(formatUnit(2.45, 'km', 1)).toBe(`2,5${NBSP}km`);
    expect(formatPercent(0.651)).toBe(`65${NNBSP}%`);
    expect(formatBytes(312 * 1024)).toBe(`312${NBSP}Kio`);
  });

  it('formats dates as dd/MM/yyyy in Europe/Paris', () => {
    expect(formatDate('2026-06-14')).toBe('14/06/2026');
    expect(formatDateTime('2026-06-14T22:30:00Z')).toBe('15/06/2026 00:30');
  });

  it('adds narrow no-break spaces before high punctuation and inside guillemets', () => {
    expect(frenchPunctuation('Attention : « oui » ?')).toBe(`Attention${NNBSP}: «${NNBSP}oui${NNBSP}»${NNBSP}?`);
  });
});
