import { describe, expect, it } from 'vitest';
import { DEFAULT_VIEWS, matchingView, normalizeState, sameState, viewHref, viewState, viewsFor } from './views.svelte';

describe('views', () => {
  it('keeps only view params, sorted', () => {
    const p = new URLSearchParams('tri=-date&fiche=o:1&sel=o:2&vue=1,2,3&esp=pygargus&q=R12');
    expect(viewState(p)).toBe('esp=pygargus&q=R12&tri=-date');
  });
  it('normalizes leading question mark and order', () => {
    expect(normalizeState('?tri=a&esp=b')).toBe('esp=b&tri=a');
    expect(sameState('mes=1', '?mes=1&fiche=x')).toBe(true);
  });
  it('builds hrefs per kind', () => {
    expect(viewHref({ kind: 'nests', state: 'statut=located' })).toBe('/nids?statut=located');
    expect(viewHref({ kind: 'map', state: '' })).toBe('/carte');
  });
  it('lists defaults of a kind and detects the current one', () => {
    const nests = viewsFor('nests', []);
    expect(nests.map((v) => v.id)).toEqual(['default:nids-a-proteger', 'default:envols-de-la-saison']);
    expect(matchingView(nests, 'statut=located,marked')?.name).toBe('Nids à protéger');
    expect(matchingView(nests, '')).toBeNull();
    expect(DEFAULT_VIEWS).toHaveLength(4);
  });
});
