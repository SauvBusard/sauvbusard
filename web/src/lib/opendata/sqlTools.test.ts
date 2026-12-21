import { describe, expect, it } from 'vitest';
import { buildCompletionSchema, errorPosition, stripSemicolon } from './sqlTools';

describe('stripSemicolon', () => {
  it('removes trailing semicolons and spaces', () => {
    expect(stripSemicolon('SELECT 1; \n')).toBe('SELECT 1');
    expect(stripSemicolon('SELECT 1')).toBe('SELECT 1');
  });
});

describe('errorPosition', () => {
  it('reads the caret of a DuckDB parser error', () => {
    const sql = 'SELECT 1;\nSELEC x';
    const message = 'Parser Error: syntax error at or near "x"\nLINE 2: SELEC x\n               ^';
    const pos = errorPosition(message, sql);
    expect(pos).toEqual({ line: 2, column: 8, offset: 17, length: 1 });
  });

  it('falls back to the quoted token', () => {
    const pos = errorPosition('Parser Error: syntax error at or near "FROMM"', 'SELECT a FROMM t');
    expect(pos).toMatchObject({ line: 1, column: 10, offset: 9, length: 5 });
  });

  it('returns null without hint', () => {
    expect(errorPosition('boom', 'SELECT 1')).toBeNull();
  });
});

describe('buildCompletionSchema', () => {
  it('attaches types and descriptions', () => {
    const schema = buildCompletionSchema(
      [{ name: 'nests', rows: 42, columns: [{ name: 'habitat', type: 'VARCHAR' }] }],
      (t, c) => (t === 'nests' && c === 'habitat' ? 'Culture' : undefined),
    );
    expect(schema.nests!.self.detail).toBe('42 lignes');
    expect(schema.nests!.children[0]).toEqual({ label: 'habitat', type: 'property', detail: 'VARCHAR', info: 'Culture' });
  });
});
