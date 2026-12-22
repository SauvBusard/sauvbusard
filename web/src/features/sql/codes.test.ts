import { describe, expect, it } from 'vitest';
import { codeCompletions, codeContext } from './codes';

const lists = { species: { montagu: 'Busard cendré', saint_martin: 'Busard Saint-Martin' }, nest_status: { success: 'Réussi' } };

describe('codeContext', () => {
  it('detects a quoted value after =', () => {
    expect(codeContext("SELECT * FROM nests WHERE species = 'mo")).toEqual({ column: 'species', list: 'species', quoted: true, from: 37 });
  });
  it('detects an unquoted value', () => {
    expect(codeContext('WHERE status = ')?.quoted).toBe(false);
    expect(codeContext('WHERE n.status=')?.list).toBe('nest_status');
  });
  it('handles IN lists', () => {
    expect(codeContext("WHERE species IN ('a', '")?.list).toBe('species');
  });
  it('ignores unknown columns and other contexts', () => {
    expect(codeContext("WHERE count = '")).toBeNull();
    expect(codeContext('SELECT species')).toBeNull();
  });
});

describe('codeCompletions', () => {
  it('quotes the code when no quote is typed', () => {
    const ctx = codeContext('WHERE species = ')!;
    expect(codeCompletions(lists, ctx)[0]).toMatchObject({ label: 'montagu', detail: 'Busard cendré', apply: "'montagu'" });
  });
  it('does not requote inside a quote', () => {
    const ctx = codeContext("WHERE species = '")!;
    expect(codeCompletions(lists, ctx)[0]!.apply).toBe('montagu');
  });
});
