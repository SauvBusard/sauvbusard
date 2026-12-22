import { describe, expect, it } from 'vitest';
import { describeEditor } from './conflict';

const NOW = Date.parse('2026-12-22T10:00:00Z');

describe('describeEditor', () => {
  it('names the editor with a relative and an absolute date', () => {
    expect(describeEditor('2026-12-22T09:57:00Z', 'obs_alice', NOW)).toBe('Dernière modification par obs_alice il y a 3 minutes (22/12/2026 10:57).');
  });

  it('falls back to a generic editor when the pseudonym is null', () => {
    expect(describeEditor('2026-12-21T10:00:00Z', null, NOW)).toContain('par un autre utilisateur hier');
  });

  it('says just now for a fresh write', () => {
    expect(describeEditor('2026-12-22T10:00:00Z', 'obs_alice', NOW)).toContain('à l’instant');
  });

  it('uses the absolute date past thirty days', () => {
    expect(describeEditor('2026-10-01T08:00:00Z', 'obs_alice', NOW)).toBe('Dernière modification par obs_alice le 01/10/2026 10:00.');
  });

  it('survives a missing or invalid date', () => {
    expect(describeEditor(null, null, NOW)).toBe('Dernière modification par un autre utilisateur.');
    expect(describeEditor('nope', 'obs_alice', NOW)).toBe('Dernière modification par obs_alice.');
  });
});
