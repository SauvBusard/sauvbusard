import { describe, expect, it } from 'vitest';
import { normalizeValue, readableError } from './duckdb';

describe('normalizeValue', () => {
  it('converts bigint to number when safe', () => {
    expect(normalizeValue(12n, 'Int64')).toBe(12);
    expect(normalizeValue(2n ** 70n, 'Int64')).toBe((2n ** 70n).toString());
  });

  it('formats dates', () => {
    expect(normalizeValue(Date.UTC(2026, 5, 3), 'Date32<DAY>')).toBe('2026-06-03');
  });

  it('keeps nulls and strings', () => {
    expect(normalizeValue(null, 'Utf8')).toBeNull();
    expect(normalizeValue('x', 'Utf8')).toBe('x');
  });
});

describe('decimal and errors', () => {
  it('applies the decimal scale', () => {
    expect(normalizeValue({ toString: () => '150' }, 'Decimal[5e+2]')).toBe(1.5);
  });

  it('extracts the DuckDB exception message', () => {
    expect(readableError(new Error('{"exception_type":"Parser","exception_message":"syntax error"}'))).toBe('syntax error');
    expect(readableError(new Error('plain'))).toBe('plain');
  });
});
