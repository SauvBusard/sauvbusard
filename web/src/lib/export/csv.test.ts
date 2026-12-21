import { describe, expect, it } from 'vitest';
import { csvCell, csvFilename, tableToCsv, toCsv } from './csv';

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
    expect(out).toBe('a,b\r\n1,x\r\n,"y,z"\r\n');
    expect(out.charCodeAt(0)).not.toBe(0xfeff);
  });

  it('uses CRLF record separators (RFC 4180) and keeps newlines inside quoted cells', () => {
    const out = toCsv(['a'], [['l1\nl2']]);
    expect(out).toBe('a\r\n"l1\nl2"\r\n');
  });

  it('neutralises spreadsheet formulas but keeps negative numbers', () => {
    expect(csvCell('=SUM(A1)')).toBe("'=SUM(A1)");
    expect(csvCell('@cmd')).toBe("'@cmd");
    expect(csvCell('-cmd')).toBe("'-cmd");
    expect(csvCell('-12.5')).toBe('-12.5');
    expect(csvCell(-3)).toBe('-3');
  });

  it('never exports farmer_contact, whatever the entry point', () => {
    expect(toCsv(['id', 'farmer_contact', 'x'], [[1, 'secret', 2]])).toBe('id,x\r\n1,2\r\n');
    const columns = [
      { key: 'id', label: 'Identifiant', value: (r: { id: string; farmer_contact: string }) => r.id },
      { key: 'farmer_contact', label: 'Contact', value: (r: { id: string; farmer_contact: string }) => r.farmer_contact },
    ];
    const out = tableToCsv(columns, [{ id: 'a', farmer_contact: 'secret' }], ['farmer_contact', 'id']);
    expect(out).toBe('Identifiant\r\na\r\n');
    expect(out).not.toContain('secret');
    expect(toCsv(['Contact agriculteur (farmer_contact)'], [['secret']])).not.toContain('secret');
  });

  it('exports only the visible columns, in their displayed order', () => {
    const columns = [
      { key: 'a', label: 'A', value: (r: number[]) => r[0]! },
      { key: 'b', label: 'B', value: (r: number[]) => r[1]! },
      { key: 'c', label: 'C', value: (r: number[]) => r[2]! },
    ];
    expect(tableToCsv(columns, [[1, 2, 3]], ['c', 'a', 'zz'])).toBe('C,A\r\n3,1\r\n');
    expect(tableToCsv(columns, [[1, 2, 3]])).toBe('A,B,C\r\n1,2,3\r\n');
  });

  it('builds a dated, safe file name', () => {
    expect(csvFilename('Nids 2026', new Date('2026-12-21T10:00:00Z'))).toBe('nids-2026-2026-12-21.csv');
  });
});
