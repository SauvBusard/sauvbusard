import { describe, expect, it } from 'vitest';
import { csvCell, toCsv } from './csv';

describe('csv', () => {
  it('quotes cells containing separators, quotes and newlines', () => {
    expect(csvCell('a,b')).toBe('"a,b"');
    expect(csvCell('dit "oui"')).toBe('"dit ""oui"""');
    expect(csvCell('l1\nl2')).toBe('"l1\nl2"');
    expect(csvCell(null)).toBe('');
    expect(csvCell(true)).toBe('true');
  });

  it('writes a header and rows without BOM', () => {
    const out = toCsv(['a', 'b'], [[1, 'x'], [null, 'y,z']]);
    expect(out).toBe('a,b\n1,x\n,"y,z"\n');
    expect(out.charCodeAt(0)).not.toBe(0xfeff);
  });
});
