import { describe, expect, it } from 'vitest';
import { formatBytes } from '../../lib/ui/format';
import { bytesOrDash, shortAt, sinceLabel, takenAt } from './when';

describe('admin dates', () => {
  const at = '2026-12-28T16:34:00Z';

  it('writes the reading date in full', () => {
    expect(takenAt(at)).toBe('le 28/12/2026 à 17:34');
  });

  it('writes a short date and time', () => {
    expect(shortAt(at)).toBe('28/12 à 17:34');
  });

  it('shows a dash for an empty size', () => {
    expect(bytesOrDash(0, formatBytes)).toBe('–');
    expect(bytesOrDash(null, formatBytes)).toBe('–');
    expect(bytesOrDash(2048, formatBytes)).toBe(formatBytes(2048));
  });

  it('keeps long gaps relative', () => {
    const now = new Date(2026, 11, 28).getTime();
    expect(sinceLabel(null, now)).toBe('–');
    expect(sinceLabel(new Date(2026, 11, 26).toISOString(), now)).toBe('avant-hier');
    expect(sinceLabel(new Date(2026, 8, 28).toISOString(), now)).toBe('il y a 3 mois');
    expect(sinceLabel(new Date(2024, 11, 28).toISOString(), now)).toBe('il y a 2 ans');
  });
});
