import { describe, expect, it } from 'vitest';
import { csvCell, toCsv } from './csv';

describe('csv', () => {
  it('quotes separators, quotes and line breaks', () => {
    expect(csvCell('a,b')).toBe('"a,b"');
    expect(csvCell('dit "oui"')).toBe('"dit ""oui"""');
    expect(csvCell('a\nb')).toBe('"a\nb"');
  });
  it('neutralises formulas', () => {
    for (const s of ['=1+1', '+2', '-3', '@SUM(A1)']) expect(csvCell(s)).toBe(`'${s}`);
  });
  it('serialises objects and nulls', () => {
    expect(csvCell(null)).toBe('');
    expect(csvCell({ a: 1 })).toBe('"{""a"":1}"');
  });
  it('starts with a BOM and ends each row with CRLF', () => {
    expect(toCsv(['x', 'y'], [[1, 'a']])).toBe('\uFEFFx,y\r\n1,a\r\n');
  });
});
