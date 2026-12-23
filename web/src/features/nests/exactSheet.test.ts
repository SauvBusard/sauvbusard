import { beforeEach, describe, expect, it, vi } from 'vitest';
import { EXACT_SHEET_CONFIRM, exactSheetError, exactSheetUrl } from './exactSheet';

describe('exact nest sheet export', () => {
  beforeEach(() => {
    vi.stubGlobal('window', { location: { origin: 'http://site.test' } });
  });

  it('targets one nest with the exact flag', () => {
    const url = new URL(exactSheetUrl('n-1'));
    expect(url.pathname.endsWith('/exports/nests.csv')).toBe(true);
    expect(url.searchParams.get('exact')).toBe('true');
    expect(url.searchParams.get('nest_id')).toBe('n-1');
    expect(url.searchParams.has('year')).toBe(false);
    expect(url.searchParams.has('sector_id')).toBe(false);
  });

  it('warns the file is for verified members and no longer mentions the audit log', () => {
    expect(EXACT_SHEET_CONFIRM).toContain('membres vérifiés');
    expect(EXACT_SHEET_CONFIRM).not.toMatch(/audit|journal|votre nom/);
  });

  it('explains the refusals', () => {
    expect(exactSheetError(403)).toContain('pas autorisé');
    expect(exactSheetError(404)).toContain('corbeille');
    expect(exactSheetError(500)).toBe('Export de la fiche impossible.');
  });
});
