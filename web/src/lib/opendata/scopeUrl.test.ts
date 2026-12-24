import { describe, expect, it } from 'vitest';
import { parseScope, scopeParams } from './scopeUrl';

describe('outside territory scope', () => {
  it('round trips the hors parameter', () => {
    const state = parseScope(new URLSearchParams('hors=1&annee=2025'), 2026);
    expect(state.outside).toBe(true);
    expect(scopeParams(state, 2026).hors).toBe('1');
    expect(parseScope(new URLSearchParams(), 2026).outside).toBe(false);
    expect(scopeParams(parseScope(new URLSearchParams(), 2026), 2026).hors).toBeNull();
  });
});
