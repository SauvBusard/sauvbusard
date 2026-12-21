import { describe, expect, it } from 'vitest';
import { canonicalSearch } from '../../lib/url/core';
import { parseScope, scopeParams } from '../../lib/opendata/scopeUrl';
import './routes';

describe('analysis URL parameters', () => {
  it('survive the strict normalisation of a loaded URL', () => {
    const search = canonicalSearch(new URLSearchParams('annee=2025&x=semaine:20-26,culture:LUZ&comparer=1'), { strict: true });
    const params = new URLSearchParams(search);
    expect(params.get('x')).toBe('semaine:20-26,culture:LUZ');
    expect(params.get('comparer')).toBe('1');
  });

  it('keeps the all-seasons choice through a reload', () => {
    const written = scopeParams(parseScope(new URLSearchParams('annee=0'), 2026), 2026);
    expect(written.annee).toBe('0');
    const reloaded = canonicalSearch(new URLSearchParams({ annee: written.annee! }), { strict: true });
    expect(parseScope(new URLSearchParams(reloaded), 2026).year).toBeNull();
  });
});
