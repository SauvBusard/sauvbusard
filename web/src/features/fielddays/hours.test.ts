import { describe, expect, it } from 'vitest';
import { hoursText, parseHours } from './hours';

describe('hours entry', () => {
  it.each([
    ['4,5', 270],
    ['4.5', 270],
    [' 8 ', 480],
    ['0,25', 15],
    ['24', 1440],
    ['0', 0],
  ])('reads %s as %d minutes', (text, minutes) => {
    expect(parseHours(text)).toEqual({ minutes });
  });

  it('keeps the field empty as no duration', () => {
    expect(parseHours('')).toEqual({ minutes: null });
    expect(parseHours('  ')).toEqual({ minutes: null });
  });

  it.each(['abc', '4h30', '-1', '1,2,3', '24,1'])('refuses %s', (text) => {
    const r = parseHours(text);
    expect(r.minutes).toBeNull();
    expect(r.error).toBeTruthy();
  });

  it('writes minutes back as French decimal hours', () => {
    expect(hoursText(270)).toBe('4,5');
    expect(hoursText(480)).toBe('8');
    expect(hoursText(null)).toBe('');
    expect(hoursText(parseHours('3,75').minutes)).toBe('3,75');
  });
});
