import { describe, expect, it } from 'vitest';
import { pendingAge } from './pending';

const NOW = Date.parse('2026-12-22T12:00:00Z');

describe('pendingAge', () => {
  it('returns null for an empty queue or a bad date', () => {
    expect(pendingAge(null, NOW)).toBeNull();
    expect(pendingAge('x', NOW)).toBeNull();
  });

  it('counts whole days and stays neutral under seven', () => {
    expect(pendingAge('2026-12-22T08:00:00Z', NOW)).toEqual({ days: 0, label: 'Le plus ancien attend depuis moins d’un jour', tone: 'neutral' });
    expect(pendingAge('2026-12-21T08:00:00Z', NOW)).toMatchObject({ days: 1, label: 'Le plus ancien attend depuis 1 jour', tone: 'neutral' });
    expect(pendingAge('2026-12-16T13:00:00Z', NOW)).toMatchObject({ days: 5, tone: 'neutral' });
  });

  it('warns from seven days', () => {
    expect(pendingAge('2026-12-15T12:00:00Z', NOW)).toMatchObject({ days: 7, label: 'Le plus ancien attend depuis 7 jours', tone: 'warning' });
  });
});
