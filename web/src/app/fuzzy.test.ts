import { describe, expect, it } from 'vitest';
import { fuzzyFilter, fuzzyScore } from './fuzzy';

describe('fuzzy search', () => {
  it('ranks prefix, word, substring, initials, subsequence', () => {
    expect(fuzzyScore('atel', 'Atelier SQL')).toBe(3);
    expect(fuzzyScore('sql', 'Atelier SQL')).toBe(2.5);
    expect(fuzzyScore('nolog', 'Phénologie')).toBe(2);
    expect(fuzzyScore('tdb', 'Tableau de bord')).toBe(1.5);
    expect(fuzzyScore('zzz', 'Carte')).toBe(0);
  });

  it('ignores accents and ranks better matches first', () => {
    expect(fuzzyFilter('pheno', ['Carte', 'Phénologie'], (s) => s)).toEqual(['Phénologie']);
    expect(fuzzyFilter('sql', ['Données ouvertes', 'Atelier SQL'], (s) => s)[0]).toBe('Atelier SQL');
  });
});
